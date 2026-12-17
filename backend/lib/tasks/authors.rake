require "csv"

namespace :authors do
  desc "Link every book to Author records from its author string, and copy book countries onto authors (single-author books only). Safe to re-run."
  task backfill: :environment do
    linked = 0
    Book.where.missing(:book_authors).find_each do |book|
      book.sync_authors
      linked += 1
    end

    copied = 0
    unclear = []
    Book.where.not(country_of_origin: nil).includes(:authors).find_each do |book|
      if book.authors.many?
        # The book's one country may belong to only one of them.
        unclear << book if book.authors.any? { |author| author.country_code.blank? }
      elsif (author = book.authors.first) && author.country_code.blank?
        author.update!(country_code: book.country_of_origin)
        copied += 1
      end
    end

    puts "Linked #{linked} books; #{Author.count} authors. Copied #{copied} countries from books to authors."
    unclear.each do |book|
      warn "Set by hand, book #{book.id} (#{book.title}, #{book.country_of_origin}) has co-authors: " \
        "#{book.authors.map { |author| "#{author.name} [#{author.id}]" }.join(", ")}"
    end
  end

  desc "List authors of books clubs have read that lack a gender or country (the backfill worklist), as CSV"
  task missing: :environment do
    authors = Author
      .joins(books: :book_reads)
      .where("authors.gender = ? OR authors.country_code IS NULL", Author.genders[:unknown])
      .group("authors.id")
      .order(Arel.sql("COUNT(DISTINCT book_reads.id) DESC"), :name)
      .select("authors.*, COUNT(DISTINCT book_reads.id) AS reads_count")

    puts CSV.generate_line(%w[author_id name gender country reads])
    authors.each do |author|
      gender = author.gender_unknown? ? nil : author.gender
      puts CSV.generate_line([ author.id, author.name, gender, author.country_code, author.reads_count ])
    end
    warn "#{authors.length} authors to fill in. gender: #{Author.genders.keys.join("/")}; " \
      "country: ISO code (ET) or English name (Ethiopia). Then run: bin/rails \"authors:import[path/to/file.csv]\""

    unlinked = Book.where.missing(:book_authors).where(id: BookRead.select(:book_id), country_of_origin: nil).pluck(:id)
    warn "Club-read books with no known author or country (set their country in the book admin): #{unlinked.join(", ")}" if unlinked.any?
  end

  desc "Set authors' gender and country from a CSV with author_id, gender and country columns"
  task :import, [ :path ] => :environment do |_, args|
    abort "Usage: bin/rails \"authors:import[path/to/file.csv]\"" if args[:path].blank?

    updated = 0
    skipped = []
    CSV.foreach(args[:path], headers: true) do |row|
      author = Author.find_by(id: row["author_id"])
      next skipped << "row #{row["author_id"]}: no such author" unless author

      changes = {}
      gender = row["gender"].to_s.strip.downcase
      if gender.present?
        next skipped << "#{author.name}: unknown gender #{gender.inspect}" unless Author.genders.key?(gender)
        changes[:gender] = gender
      end

      country = row["country"].to_s.strip
      if country.present?
        code = CountryCodes.name_for(country.upcase) ? country.upcase : CountryCodes.code_for(country)
        next skipped << "#{author.name}: unknown country #{country.inspect}" unless code
        changes[:country_code] = code
      end

      next if changes.empty?

      if author.update(changes)
        updated += 1
      else
        skipped << "#{author.name}: #{author.errors.full_messages.to_sentence}"
      end
    end

    puts "Updated #{updated} authors."
    skipped.each { |line| warn "Skipped #{line}" }
  end

  desc "Merge one author into another (same person written two ways): authors:merge[keep_id,drop_id]"
  task :merge, [ :keep_id, :drop_id ] => :environment do |_, args|
    keep = Author.find(args[:keep_id])
    drop = Author.find(args[:drop_id])
    keep.absorb!(drop)
    puts "Merged #{drop.name.inspect} into #{keep.name.inspect}; it now has #{keep.books.count} books."
  end
end
