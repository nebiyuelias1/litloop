module Books
  # Tags a book with the genres its source_categories map to (see Genres).
  # Safe to repeat: it replaces the genres it gave the book before, and leaves
  # the book alone once someone has picked a genre by hand.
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
        assign unless genre_tags.manual.exists?
      end
      @book.tags.reset
      genre_tags.joins(:tag).pluck("tags.name")
    end

    private

    def assign
      names = Genres.for(@book.source_categories)
      genre_tags.auto.where.not(tag: Tag.where(name: names)).delete_all

      names.each do |name|
        BookTag.create_with(source: :auto).find_or_create_by!(book: @book, tag: Tag.find_or_create_by!(name: name))
      end
    end

    def genre_tags
      BookTag.where(book: @book, tag: Tag.where(name: Genres::NAMES))
    end
  end
end
