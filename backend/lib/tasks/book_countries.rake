require "csv"

namespace :books do
  desc "List books clubs have read that have no author's country yet (the backfill worklist), as CSV"
  task missing_countries: :environment do
    books = Book
      .joins(:book_reads)
      .where(country_of_origin: nil)
      .group("books.id")
      .order(Arel.sql("COUNT(book_reads.id) DESC"), :title)
      .select("books.*, COUNT(book_reads.id) AS reads_count")

    puts CSV.generate_line(%w[book_id country title author reads])
    books.each do |book|
      puts CSV.generate_line([ book.id, nil, book.title, book.author, book.reads_count ])
    end
    warn "#{books.length} books to fill in. Put an ISO code (ET) or English name (Ethiopia) in the country column, " \
      "then run: bin/rails \"books:import_countries[path/to/file.csv]\""
  end

  desc "Set authors' countries from a CSV with book_id and country columns (ISO code or English name)"
  task :import_countries, [ :path ] => :environment do |_, args|
    abort "Usage: bin/rails \"books:import_countries[path/to/file.csv]\"" if args[:path].blank?

    updated = 0
    skipped = []
    CSV.foreach(args[:path], headers: true) do |row|
      value = row["country"].to_s.strip
      next if value.blank?

      code = CountryCodes.name_for(value.upcase) ? value.upcase : CountryCodes.code_for(value)
      book = Book.find_by(id: row["book_id"])
      if book.nil?
        skipped << "row #{row["book_id"]}: no such book"
      elsif code.nil?
        skipped << "book #{book.id} (#{book.title}): unknown country #{value.inspect}"
      elsif book.update(country_of_origin: code)
        updated += 1
      else
        skipped << "book #{book.id} (#{book.title}): #{book.errors.full_messages.to_sentence}"
      end
    end

    puts "Updated #{updated} books."
    skipped.each { |line| warn "Skipped #{line}" }
  end
end
