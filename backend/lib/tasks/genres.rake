require "csv"

namespace :genres do
  desc "Look up genres for books clubs have read that have none. Safe to re-run: it only asks about books still without one."
  task find_for_club_books: :environment do
    tagged = not_found = failed = gone = 0
    # An admin took the genres off curated books, and looking them up won't change that.
    books = Book.without_genre.where(genres_curated: false, id: BookRead.select(:book_id)).order(:id).to_a

    books.each_with_index do |book, index|
      # Both APIs limit how fast they can be asked.
      sleep 1 if index.positive? && !Rails.env.test?

      Books::FindCategories.call(book)
      genres = book.reload.tags.pluck(:name) & Genres::NAMES
      genres.any? ? tagged += 1 : not_found += 1
      puts "#{book.title}: #{genres.to_sentence.presence || "no genre found"}"
    rescue Books::FindCategories::LookupFailed
      failed += 1
      # The job, not another run of this task: a book that got only "Fiction" has
      # a genre now, so this wouldn't ask again.
      FindBookGenresJob.set(wait: 1.hour).perform_later(book.id)
      puts "#{book.title}: a provider didn't answer"
    rescue ActiveRecord::RecordNotFound
      gone += 1
      puts "#{book.title}: deleted or merged meanwhile"
    end

    puts "#{books.size} club books had no genre: #{tagged} tagged, #{not_found} not found, #{failed} queued to try again in an hour, #{gone} gone."
    puts "List the rest with: bin/rails genres:missing" if not_found.positive?
  end

  desc "List books clubs have read that have no genre, most read first, as CSV (tag them in the book admin)"
  task missing: :environment do
    reads = BookRead.where.not(book_id: nil).group(:book_id).count
    books = Book.without_genre.where(genres_curated: false, id: reads.keys).sort_by { |book| [ -reads[book.id], book.id ] }

    puts CSV.generate_line(%w[book_id title author reads categories])
    books.each { |book| puts CSV.generate_line([ book.id, book.title, book.author, reads[book.id], book.source_categories.join("; ") ]) }
    warn "#{books.size} club books without a genre. Genres: #{Genres::NAMES.join(", ")}"
  end

  desc "Derive every book's genres again from its saved categories, after changing the rules in Genres"
  task remap: :environment do
    derived = 0
    # Compared as text: where.not(source_categories: []) matches every book.
    Book.where.not("source_categories = ?", "[]").find_each do |book|
      # Reloads the book, whose categories may have changed since its batch was read.
      book.with_lock { Books::AssignGenres.call(book) }
      derived += 1
    rescue ActiveRecord::RecordNotFound
      next # deleted or merged meanwhile
    end
    puts "Derived genres for #{derived} books; #{Book.without_genre.count} books have none."
  end
end
