require "csv"

namespace :books do
  desc "Score likely-duplicate books and add them to the admin review queue (/admin/book_duplicate_candidates)"
  task find_duplicates: :environment do
    result = Books::DuplicateScanner.new.call
    puts "Duplicate pairs: #{result.created} new, #{result.updated} rescored, #{result.removed} no longer matching."
    puts "#{BookDuplicateCandidate.pending.count} pairs waiting for review."
  end

  desc "List books clubs have read that lack a first-published year, as CSV, with Open Library's suggestion filled in to check"
  task missing_years: :environment do
    books = Book
      .joins(:book_reads)
      .where(first_published_year: nil)
      .group("books.id")
      .order(Arel.sql("COUNT(DISTINCT book_reads.id) DESC"), :title)
      .select("books.*, COUNT(DISTINCT book_reads.id) AS reads_count")
      .to_a

    failed = 0
    puts CSV.generate_line(%w[book_id title author edition_date reads first_published_year matched_title matched_url])
    books.each_with_index do |book, index|
      sleep 1 if index.positive? && !Rails.env.test? # Open Library asks for about one request a second

      # "(English Edition)" and colons would break the title: search.
      matches = BookLookup::Providers::OpenLibrary.new(
        title: book.title.gsub(/\([^)]*\)/, " ").tr(":", " ").squish.presence || book.title,
        author: (book.author unless book.author_unknown?),
        max_candidates: 1
      ).search
      failed += 1 if matches.nil?
      match = matches&.first
      puts CSV.generate_line([ book.id, book.title, book.author, book.published_at, book.reads_count,
        match&.published_at&.year, match&.title, match&.source_url ])
    end

    warn "#{books.size} books to check. The years are Open Library's guesses and some are wrong: correct or clear " \
      "each one (BC years are negative), then run: bin/rails \"books:import_years[path/to/file.csv]\""
    warn "Open Library didn't answer for #{failed} books; run this again later for their suggestions." if failed.positive?
  end

  desc "Set books' first-published years from a checked CSV with book_id and first_published_year columns"
  task :import_years, [ :path ] => :environment do |_, args|
    abort "Usage: bin/rails \"books:import_years[path/to/file.csv]\"" if args[:path].blank?

    updated = 0
    skipped = []
    CSV.foreach(args[:path], headers: true) do |row|
      year = row["first_published_year"].to_s.strip
      next if year.blank?

      book = Book.find_by(id: row["book_id"])
      next skipped << "row #{row["book_id"]}: no such book" unless book

      if book.update(first_published_year: year)
        updated += 1
      else
        skipped << "#{book.title}: #{book.errors.full_messages.to_sentence}"
      end
    end

    puts "Updated #{updated} books."
    skipped.each { |line| warn "Skipped #{line}" }
  end
end
