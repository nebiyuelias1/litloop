module Books
  # Asks Google Books and Open Library for a saved book's categories, which tag
  # it with genres (see Books::AssignGenres). Unlike the search box, this waits
  # for every provider.
  class FindCategories
    # A provider couldn't answer and the others didn't settle the book's genre:
    # try later. Categories the others gave are saved already.
    LookupFailed = Class.new(StandardError)

    def self.call(book)
      new(book).call
    end

    # Whether looking further can't improve the book's genres. "Fiction" alone
    # can: another provider may know which kind.
    def self.settled?(book)
      book.genres_picked? || (Genres.for(book.source_categories) - [ Genres::FICTION.name ]).any?
    end

    def initialize(book, finder: nil, matcher: DuplicateMatcher.new)
      @book = book
      @matcher = matcher
      @finder = finder || BookLookup::Finder.new(title: book.title, author: (book.author unless book.author_unknown?), max_candidates: 5)
    end

    # The book's categories, or nil when no provider has any for this book.
    def call
      results = @finder.results

      # The lookup takes seconds, so someone may have edited or merged the book
      # meanwhile: match and save against the book as it is now.
      categories = @book.with_lock { save(categories_from(results)) }
      if !@finder.complete? && !self.class.settled?(@book)
        raise LookupFailed, "no answer from every provider for book #{@book.id}"
      end

      categories
    rescue ActiveRecord::RecordNotFound
      nil # deleted, or merged into another book, during the lookup
    end

    private

    def save(categories)
      return if categories.empty?

      # Old imports can lack fields that are required now; that's no reason to skip them.
      @book.update_attribute(:source_categories, @book.source_categories | categories)
      @book.source_categories
    end

    # From every result for this book. Results with exactly its title are enough
    # when they give a genre: one that adds a subtitle can be a spin-off.
    def categories_from(results)
      matching = results.select { |result| result.categories.present? && same_book?(result) }
      same_title, longer_title = matching.partition { |result| normalize(result.title) == normalize(@book.title) }

      categories = same_title.flat_map(&:categories).uniq
      Genres.for(categories).any? ? categories : categories | longer_title.flat_map(&:categories)
    end

    # Title and author have to match. ISBNs are left out: some in the catalogue
    # belong to other books, and the matcher trusts a shared one completely.
    # That's also why this checks each result, not BookLookup::Merger's groups.
    def same_book?(result)
      return false if result.title.blank?

      found = Book.new(title: result.title, author: result.author)
      @matcher.match(@matcher.profile(@book), found, same_work: true).score >= CatalogueMatch::MIN_SCORE
    end

    def normalize(title) = DuplicateMatcher.normalize(title)
  end
end
