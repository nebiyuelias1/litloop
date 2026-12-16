module Books
  # Repairs ISBNs on books created by `import_books:sync_books` before it was
  # fixed in #162: it wrote each row's publisher into `isbn`, so those books
  # have a publisher name ("Pearson UK") as their ISBN and lost the real one.
  # find_or_create_by! never updates existing books, so re-running the import
  # doesn't fix them.
  #
  # Books are matched the way the importer created them (title + source). A
  # book is only touched when its isbn equals that row's publisher (the bug's
  # signature) or is blank, so ISBNs set any other way are left alone.
  class IsbnRepair
    Result = Struct.new(:fixed, :cleared, :untouched, keyword_init: true)

    def initialize(rows, dry_run: false)
      @rows = rows
      @dry_run = dry_run
    end

    def call
      result = Result.new(fixed: 0, cleared: 0, untouched: 0)

      @rows.each do |row|
        book = Book.find_by(title: row["title"], source: row["source"])
        next unless book

        publisher = row["publisher"].to_s.strip
        corrupted = publisher.present? && book.isbn.to_s.strip == publisher
        unless corrupted || (book.isbn.blank? && row["isbn"].present?)
          result.untouched += 1
          next
        end

        isbn = row["isbn"].to_s.strip.presence
        isbn ? result.fixed += 1 : result.cleared += 1
        book.update!(isbn: isbn) unless @dry_run
      end

      result
    end
  end
end
