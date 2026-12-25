class Book < ApplicationRecord
  # Stored when a catalogue source has no author, since author is required.
  # Views show the translated t("unknown_author") instead (see #author_unknown?).
  UNKNOWN_AUTHOR = "Unknown Author".freeze

  validates :title, presence: true
  validates :author, presence: true
  # The cover proxy (BooksController#cover) fetches this, so only web URLs.
  validate :cover_image_is_a_web_url, if: -> { cover_image.present? && will_save_change_to_cover_image? }
  # Per-book author's country (ISO code), used only when none of the linked
  # authors has one (see #country_codes).
  validates :country_of_origin, inclusion: { in: CountryCodes::CODES }, allow_nil: true

  # The year the work first came out, checked by a person (books:missing_years).
  # published_at is the edition's date, which can be decades later. Negative
  # years are BC.
  validates :first_published_year, allow_nil: true, numericality: {
    only_integer: true, other_than: 0,
    greater_than_or_equal_to: -3000, less_than_or_equal_to: ->(_) { Date.current.year + 1 }
  }

  normalizes :country_of_origin, with: ->(code) { code.strip.upcase.presence }

  has_many :book_tags, dependent: :destroy
  has_many :tags, through: :book_tags, after_remove: :keep_genre_removed
  has_many :ratings, dependent: :destroy
  has_many :reviews, dependent: :destroy
  has_many :book_reads, dependent: :destroy
  has_many :book_clubs, through: :book_reads
  has_many :book_authors, -> { order(:position) }, dependent: :destroy, inverse_of: :book
  has_many :authors, through: :book_authors

  # The author string is what people see and search; the Author records
  # behind it are re-derived whenever it changes (see AuthorNames), unless
  # someone picked the authors in the same save.
  before_update :clear_previous_authors_country, if: :will_save_change_to_author?
  after_save :sync_authors, if: -> { saved_change_to_author? && !@authors_picked }
  after_save { @authors_picked = false }

  # Raw categories from the book's sources, kept as they came; its genre tags
  # are derived from them. They can arrive from a search result's form, so cap
  # them, well above the catalogue CSV's joined categories ("History|Law|...").
  normalizes :source_categories, apply_to_nil: true, with: ->(categories) do
    Array(categories).map { |category| category.to_s.squish.truncate(1000) }.compact_blank.uniq.first(150)
  end
  after_save -> { Books::AssignGenres.call(self) }, if: :saved_change_to_source_categories?

  after_create_commit :create_in_book_fts
  # after_create_commit  :create_telegram_discussion
  after_update_commit :update_in_book_fts
  after_destroy_commit :remove_from_book_fts

  scope :without_genre, -> { where.not(id: BookTag.joins(:tag).where(tags: { name: Genres::NAMES }).select(:book_id)) }

  scope :full_text_search, ->(query) do
    joins("join books_fts idx on books.id = idx.rowid")
      .where("books_fts match ?", sanitize_fts_query(query))
      .order(:rank)
  end

  def self.sanitize_fts_query(query)
    return "" if query.blank?
    # Escape existing double quotes and wrap the whole thing in double quotes
    # to handle special characters like apostrophes.
    # We add a * at the end for prefix matching as before.
    "\"#{query.gsub('"', '""')}\"*"
  end

  def self.rebuild_search_index
    sql_query = <<-SQL
        insert into books_fts (
          books_fts
        )
       values ('rebuild')
    SQL
    connection.execute sql_query
  end

  # mereb.shop covers are stored as 115x115 thumbnails ("-smallIII.jpg"); the
  # same path with "-large.jpg" serves 420x420, sharp enough for a grid cover.
  MEREB_THUMBNAIL = %r{\A(https://www\.mereb\.shop/Image/Product/.+)-small(?:I{1,3})?\.jpg\z}

  def cover_display_url
    return cover_image if cover_image.blank?

    cover_image.sub(MEREB_THUMBNAIL, '\1-large.jpg')
  end

  # Loads the average rating of every book in one grouped query, so a list of
  # cards doesn't run an AVG query per book. Books not passed here (or loaded
  # elsewhere) fall back to querying on demand in #average_rating.
  def self.preload_average_ratings(books)
    books = books.to_a
    ids = books.filter_map(&:id)
    averages = ids.empty? ? {} : Rating.where(book_id: ids).group(:book_id).average(:score)
    books.each { |book| book.preloaded_average_rating = averages[book.id]&.round(1) || 0 }
  end

  attr_writer :preloaded_average_rating

  def average_rating
    return @preloaded_average_rating if defined?(@preloaded_average_rating)

    ratings.average(:score)&.round(1) || 0
  end

  # ISO codes of the authors' countries; co-authors can add several.
  def country_codes
    codes = authors.filter_map(&:country_code).uniq
    codes.presence || [ country_of_origin ].compact
  end

  # The admin form always sends author_ids, so only a changed, non-empty
  # selection counts as picking authors by hand.
  def author_ids=(ids)
    chosen = Array(ids).compact_blank.map(&:to_i)
    @authors_picked = chosen.any? && chosen.sort != author_ids.sort
    super
  end

  # Links this book to an Author per name in its author string, in order.
  # Hand-made links survive until the string changes.
  def sync_authors
    names = AuthorNames.parse(author)
    transaction do
      link_authors(names.map { |name| Author.known(name) || respelled_author(name) || Author.for_name(name) })
    end
    @authors_picked = false
  end

  # Links exactly these authors, in order, whatever the author string says.
  # All or nothing: authors:backfill skips books that have any link.
  def link_authors(wanted)
    @authors_picked = true
    wanted = wanted.uniq
    transaction do
      book_authors.where.not(author_id: wanted.map(&:id)).destroy_all
      wanted.each_with_index do |person, position|
        link = book_authors.find_or_initialize_by(author: person)
        link.update!(position: position)
      end
    end
    book_authors.reset
    authors.reset
  end

  def author_unknown?
    author.blank? || author == UNKNOWN_AUTHOR
  end

  def user_rating(user)
    ratings.find_by(user: user)
  end

  # Whether someone chose the book's genres by hand: they tagged it with one, or
  # changed or removed one it had. Asks the database, since tags are often
  # edited through another copy of the record.
  def genres_picked?
    Book.exists?(id: id, genres_curated: true) ||
      BookTag.manual.joins(:tag).exists?(book_id: id, tags: { name: Genres::NAMES })
  end

  private

  # Runs when the book form drops a tag, which deletes its BookTag without callbacks.
  def keep_genre_removed(tag)
    BookTag.genre_changed_by_hand(id, tag.id) if persisted?
  end

  # When a typo in the author string is fixed, the same person keeps their
  # record (and gender and country) under the new name, unless other books
  # still use the old one.
  def respelled_author(name)
    person = book_authors.reload.map(&:author).find do |author|
      AuthorNames.respelled?(author.name, name) && author.book_authors.where.not(book_id: id).none?
    end
    person&.tap { |author| author.update!(name: name) }
  end

  # A different author makes the old one's country wrong.
  def clear_previous_authors_country
    return if country_of_origin.blank? || will_save_change_to_country_of_origin?
    return if AuthorNames.parse(author_in_database).empty? || AuthorNames.overlap?(author_in_database, author)

    self.country_of_origin = nil
  end

  def create_in_book_fts
    sql_query = <<-SQL
        insert into books_fts (
          rowid,
          title,
          author,
          description,
          publisher,
          title_en,
          title_romanized,
          author_romanized
        )
       values (?, ?, ?, ?, ?, ?, ?, ?)
    SQL

    execute_sql_with_binds sql_query,
      id, title, author, description,
      publisher, title_en, title_romanized, author_romanized
  end

  def update_in_book_fts
    transaction do
      remove_from_book_fts
      create_in_book_fts
    end
  end

  def remove_from_book_fts
    sql_query = <<-SQL
        insert into books_fts (
          books_fts,
          rowid,
          title,
          author,
          description,
          publisher,
          title_en,
          title_romanized,
          author_romanized
        )
        values ('delete', ?, ?, ?, ?, ?, ?, ?, ?)
    SQL

    execute_sql_with_binds sql_query,
      id_previously_was,
      title_previously_was,
      author_previously_was,
      description_previously_was,
      publisher_previously_was,
      title_en_previously_was,
      title_romanized_previously_was,
      author_romanized_previously_was
  end

  def execute_sql_with_binds(*statement)
    self.class.connection.execute self.class.sanitize_sql(statement)
  end

  def cover_image_is_a_web_url
    errors.add(:cover_image, :invalid) unless RemoteImage.http_url?(cover_image)
  end

  def create_telegram_discussion
    return if telegram_post_id.present?

    message_id = TelegramService.new(self).publish
    update_column(:telegram_post_id, message_id) if message_id
  end
end
