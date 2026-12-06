module Books
  # Finds the catalogue book an unsaved book (a search result about to be
  # saved, an import row) already represents, so we link to it instead of
  # creating a duplicate. Compares works, not editions, and only answers when
  # the match is strong; weaker look-alikes are left to the admin review queue.
  class CatalogueMatch
    MIN_SCORE = 0.92
    CANDIDATE_LIMIT = 10

    def self.find(book, candidates: nil, matcher: DuplicateMatcher.new)
      new(book, candidates:, matcher:).find
    end

    # candidates: books to check instead of querying (e.g. local results already loaded).
    def initialize(book, candidates: nil, matcher: DuplicateMatcher.new)
      @book = book
      @candidates = candidates
      @matcher = matcher
    end

    def find
      return if @book.title.blank?

      profile = @matcher.profile(@book)
      best = (@candidates || candidates_from_db(profile))
        .reject { |candidate| candidate.id.nil? || candidate.id == @book.id }
        .map { |candidate| [ candidate, @matcher.match(profile, candidate, same_work: true).score ] }
        .select { |_, score| score >= MIN_SCORE }
        .max_by { |candidate, score| [ score, -candidate.id ] }
      best&.first
    end

    private

    def candidates_from_db(profile)
      found = []
      if profile.isbn
        # Stored ISBNs vary in format (ISBN-10/13, hyphens), so narrow by four
        # digits the 10 and 13 forms share (just before the check digit), then
        # compare on the checked ISBN-13 form.
        isbn_like = Book.where("isbn LIKE ?", "%#{profile.isbn[-5, 4]}%").limit(50)
        found.concat(isbn_like.select { |b| DuplicateMatcher.valid_isbn(b.isbn) == profile.isbn })
      end

      queries = [ @book.title, @book.title.split(/[:፡]/).first, @book.title_en ].compact_blank.map(&:squish).uniq
      queries.each do |query|
        found.concat(Book.full_text_search(query).limit(CANDIDATE_LIMIT).to_a)
      rescue ActiveRecord::StatementInvalid => e
        # FTS rejects some inputs (stray quotes, bare operators); a miss is fine here.
        Rails.logger.warn("CatalogueMatch FTS skipped for #{query.inspect}: #{e.message}")
      end
      found.uniq(&:id)
    end
  end
end
