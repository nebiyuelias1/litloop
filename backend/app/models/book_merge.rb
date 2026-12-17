# Audit trail of a duplicate merged into another book. Doubles as a redirect
# table, so links to a merged-away book land on the book that absorbed it.
class BookMerge < ApplicationRecord
  belongs_to :merged_by, class_name: "User", optional: true

  # Follows a chain of merges (A -> B -> C) to the book that exists now.
  def self.survivor_id_for(book_id)
    seen = Set.new
    while (merge = find_by(merged_book_id: book_id)) && seen.add?(book_id)
      book_id = merge.survivor_id
    end
    book_id
  end
end
