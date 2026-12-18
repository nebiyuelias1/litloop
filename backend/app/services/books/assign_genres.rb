module Books
  # Tags a book with the genres its source_categories map to (see Genres).
  # Safe to repeat: it replaces the genres it gave the book before, and leaves
  # the book alone once someone has picked its genres by hand.
  class AssignGenres
    def self.call(book)
      new(book).call
    end

    def initialize(book)
      @book = book
    end

    # The book's genre names afterwards.
    def call
      BookTag.transaction do
        assign unless @book.genres_picked?
      end
      @book.tags.reset
      @book.tags.where(name: Genres::NAMES).pluck(:name)
    end

    private

    def assign
      names = Genres.for(@book.source_categories)
      # Every stale automatic tag, also ones whose genre has left the list.
      BookTag.auto.where(book: @book).where.not(tag: Tag.where(name: names)).delete_all

      names.each do |name|
        BookTag.create_with(source: :auto).find_or_create_by!(book: @book, tag: Tag.find_or_create_by!(name: name))
      end
    end
  end
end
