class BooksController < ApplicationController
  before_action :set_book, only: %i[show cover]

  def index
    @tags = Tag.where(id: BookTag.select(:tag_id)).order(:name).limit(10)
    @active_tag = params[:tag]

    books = Book.order(created_at: :desc)
    if @active_tag.present?
      books = books.joins(:tags).where(tags: { name: @active_tag })
    end

    @total_books = books.count unless request.format.turbo_stream?
    set_page_and_extract_portion_from books
    load_card_stats(@page.records)

    respond_to do |format|
      format.html
      format.turbo_stream
    end
  end

  def show
    @reviews = @book.reviews.includes(user: { photo_attachment: :blob }).where(parent_id: nil).order(created_at: :desc)
    @liked_review_ids = if current_user
      ReviewLike.where(user_id: current_user.id, review_id: @reviews).pluck(:review_id)
    else
      []
    end
    @review_scores = @book.ratings.where(user_id: @reviews.map(&:user_id)).pluck(:user_id, :score).to_h
    @user_score = current_user ? @book.ratings.find_by(user: current_user)&.score.to_i : 0
    @club_reads = @book.book_reads
      .joins(:book_club).merge(BookClub.visible_to(current_user))
      .includes(:book_club)
      .sort_by { |read| [ read.meetup_time >= Time.current ? 0 : 1, (read.meetup_time - Time.current).abs ] }
      .first(5)
  end

  def new
    @book = Book.new
  end

  def create
    @book = Book.new(book_params)

    # A search result can be a book we already have (stale results, a slightly
    # different title from another provider): open that one rather than
    # saving a duplicate.
    if (existing = Books::CatalogueMatch.find(@book))
      return respond_to do |format|
        format.html { redirect_to existing }
        format.json { render json: existing, status: :ok }
      end
    end

    saved = @book.save
    FindBookGenresJob.perform_later(@book.id) if saved

    respond_to do |format|
      if saved
        format.html { redirect_to @book }
        format.json { render json: @book, status: :created }
      else
        format.html { render :new, status: :unprocessable_content }
        format.json { render json: @book.errors, status: :unprocessable_content }
      end
    end
  end

  def search
    query = params[:query]
    @books = query.present? ? search_results(query) : []

    respond_to do |format|
      format.html { render layout: false }
      format.json do
        render json: @books.map { |book|
          # JSON clients save unpersisted books from these attributes, and Book
          # requires an author, so they keep the stored fallback.
          author = book.author.presence || Book::UNKNOWN_AUTHOR
          {
            id: book.id,
            title: book.title,
            author: author,
            cover_url: book.cover_image,
            persisted: book.persisted?,
            # Include attributes for unpersisted books so they can be saved
            attributes: book.persisted? ? {} : book.attributes.except("id", "created_at", "updated_at").merge("author" => author)
          }
        }
      end
    end
  end

  # A cover whose image is gone isn't tried again for this long, so crawlers
  # walking every book's cover don't refetch dead links.
  MISSING_COVER_TTL = 6.hours

  def cover
    return head(:not_found) if @book.cover_image.blank?

    cache_key = [ "book_cover", @book.id, Digest::SHA1.hexdigest(@book.cover_image) ]
    missing_key = [ *cache_key, "missing" ]

    begin
      return head(:not_found) if Rails.cache.exist?(missing_key)

      # Never URI.open: covers are URLs anyone can save (see RemoteImage).
      data, content_type = Rails.cache.fetch(cache_key, expires_in: 24.hours) do
        RemoteImage.fetch(@book.cover_image)
      end
    rescue RemoteImage::Error => e
      # Old links whose site dropped the image, or a site that's down: the
      # page shows no cover. Expected, so a warning, not an error. Only a
      # lasting failure is remembered; the next request retries the others.
      remember_missing_cover(missing_key) if e.is_a?(RemoteImage::Unavailable)
      Rails.logger.warn "Book #{@book.id} cover unavailable: #{e.message}"
      return head(:not_found)
    rescue => e
      Rails.logger.error "Failed to proxy book cover for book #{@book.id}: #{e.class}: #{e.message}"
      return head(:not_found)
    end

    response.headers["Content-Security-Policy"] = "default-src 'none'; sandbox"
    send_data data, type: content_type, disposition: "inline"
  end

  private

  # Only saves a fetch later: a cache failure mustn't turn the 404 into a 500.
  def remember_missing_cover(key)
    Rails.cache.write(key, true, expires_in: MISSING_COVER_TTL)
  rescue => e
    Rails.logger.error "Couldn't remember a missing book cover: #{e.class}: #{e.message}"
  end

  # Catalogue matches first, then books from the lookup providers. External
  # results that are already in the catalogue are shown as the catalogue book,
  # so picking one never creates a duplicate.
  def search_results(query)
    books = Book.full_text_search(query).limit(10).to_a

    if books.size < 5
      external = BookLookup.search(query).map do |result|
        book = map_lookup_result_to_book(result)
        Books::CatalogueMatch.find(book, candidates: books) || Books::CatalogueMatch.find(book) || book
      end
      books += external
    end
    books = books.uniq { |book| search_identity(book) }.first(10)

    Book.preload_average_ratings(books.select(&:persisted?))
    books
  end

  # Catalogue duplicates with the same title and author (waiting in the admin
  # review queue) show once, as the first and best-ranked of them.
  def search_identity(book)
    return book.object_id unless book.persisted?
    return book.id if book.author.blank? || book.author == Book::UNKNOWN_AUTHOR

    [ Books::DuplicateMatcher.normalize(book.title), Books::DuplicateMatcher.normalize(book.author) ]
  end

  # One grouped query each instead of a ratings/book_reads query per card.
  def load_card_stats(books)
    ids = books.map(&:id)
    @average_ratings = Rating.where(book_id: ids).group(:book_id).average(:score)
    # A read is current while its meetup is still ahead (same rule as BookClubsController#show).
    reads = BookRead.where(book_id: ids).group(:book_id).distinct
    @reading_club_counts = reads.where("meetup_time >= ?", Time.current).count(:book_club_id)
    @past_club_counts = reads.where("meetup_time < ?", Time.current).count(:book_club_id)
  end

  def map_lookup_result_to_book(result)
    Book.new(
      title: result.title,
      # Left blank so the results list shows the translated "unknown author";
      # search.html.erb fills in the stored fallback when the book is saved.
      author: result.author.presence,
      cover_image: result.cover_image,
      isbn: result.isbn,
      publisher: result.publisher,
      published_at: result.published_at,
      description: result.description,
      page_count: result.page_count,
      language: result.language,
      source: result.source,
      source_url: result.source_url
    )
  end

  def set_book
    @book = Book.find_by(id: params[:id])
    return if @book

    # A duplicate merged into another book: send old links to the one that absorbed it.
    survivor_id = BookMerge.survivor_id_for(params[:id].to_i)
    raise ActiveRecord::RecordNotFound, "Couldn't find Book with 'id'=#{params[:id]}" unless Book.exists?(survivor_id)

    redirect_to url_for(request.query_parameters.merge(id: survivor_id)), status: :moved_permanently
  end

  def book_params
    params.require(:book).permit(
      :title, :author, :description, :published_at, :language,
      :cover_image, :publisher, :isbn, :source, :source_url,
      :title_en, :title_romanized, :author_romanized, :page_count
    )
  end
end
