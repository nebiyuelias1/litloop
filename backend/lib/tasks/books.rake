namespace :books do
  desc "Score likely-duplicate books and add them to the admin review queue (/admin/book_duplicate_candidates)"
  task find_duplicates: :environment do
    result = Books::DuplicateScanner.new.call
    puts "Duplicate pairs: #{result.created} new, #{result.updated} rescored, #{result.removed} no longer matching."
    puts "#{BookDuplicateCandidate.pending.count} pairs waiting for review."
  end
end
