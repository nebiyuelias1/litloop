module Books
  # Copies the catalogue CSV's category onto the books imported from it, which
  # tags them with genres. The importer ignored that column, and it never
  # updates books that already exist.
  class ImportCategories
    Result = Struct.new(:tagged, :no_genre, :already_tagged, :not_found, keyword_init: true)

    def initialize(rows, dry_run: false)
      @rows = rows
      @dry_run = dry_run
    end

    def call
      result = Result.new(tagged: 0, no_genre: 0, already_tagged: 0, not_found: 0)

      @rows.each do |row|
        category = row["category"].to_s.squish
        next if category.blank?

        book = find_book(row)
        next result.not_found += 1 unless book
        next result.already_tagged += 1 if tagged_ids.include?(book.id)

        categories = book.source_categories | [ category ]
        Genres.for(categories).any? ? result.tagged += 1 : result.no_genre += 1
        # Old imports can lack fields that are required now.
        book.update_attribute(:source_categories, categories) unless @dry_run
      end

      result
    end

    private

    # By link, or the way the importer created it (title and source): a merge
    # or an admin can have changed either.
    def find_book(row)
      by_url[row["url"].presence] || by_title[[ row["title"], row["source"] ]]
    end

    def by_url
      @by_url ||= books.select { |book| book.source_url.present? }.index_by(&:source_url)
    end

    def by_title
      @by_title ||= books.index_by { |book| [ book.title, book.source ] }
    end

    def books
      @books ||= Book.where.not(source: nil).to_a
    end

    def tagged_ids
      @tagged_ids ||= (Book.ids - Book.without_genre.ids).to_set
    end
  end
end
