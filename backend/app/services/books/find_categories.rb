module Books
  # Asks Google Books and Open Library for a saved book's categories, which tag
  # it with genres (see Books::AssignGenres). Unlike the search box, this waits
  # for every provider.
  class FindCategories
    # A provider couldn't answer, so "nothing found" may be wrong: try later.
    LookupFailed = Class.new(StandardError)

    def self.call(book)
      new(book).call
    end

    def initialize(book, finder: nil, matcher: DuplicateMatcher.new)
      @book = book
      @matcher = matcher
      @finder = finder || BookLookup::Finder.new(title: book.title, author: (book.author unless book.author_unknown?), max_candidates: 5)
    end

    # The book's categories, or nil when no provider has any for this book.
    def call
      result = Array(@finder.find).find { |candidate| candidate.categories.present? && same_book?(candidate) }
      if result.nil?
        raise LookupFailed, "no answer from every provider for book #{@book.id}" unless @finder.complete?

        return
      end

      # Old imports can lack fields that are required now; that's no reason to skip them.
      @book.update_attribute(:source_categories, @book.source_categories | result.categories)
      @book.source_categories
    end

    private

    # Title and author have to match. ISBNs are left out: some in the catalogue
    # belong to other books, and the matcher trusts a shared one completely.
    def same_book?(result)
      found = Book.new(title: result.title, author: result.author)
      @matcher.match(@matcher.profile(@book), found, same_work: true).score >= CatalogueMatch::MIN_SCORE
    end
  end
end
