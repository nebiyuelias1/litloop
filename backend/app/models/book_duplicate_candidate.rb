class BookDuplicateCandidate < ApplicationRecord
  # Merged pairs aren't kept: merging deletes the duplicate book, and its pairs
  # with it. BookMerge is the record of a merge.
  STATUSES = %w[pending dismissed].freeze

  belongs_to :book
  belongs_to :duplicate, class_name: "Book"
  belongs_to :reviewed_by, class_name: "User", optional: true

  validates :status, inclusion: { in: STATUSES }
  validate :different_books

  # Store each pair one way round (lower id first) so the unique index sees (a, b) and (b, a) as one.
  before_validation :order_pair

  scope :pending, -> { where(status: "pending") }
  scope :involving, ->(book_ids) { where(book_id: book_ids).or(where(duplicate_id: book_ids)) }

  def books
    [ book, duplicate ]
  end

  def dismiss!(user)
    update!(status: "dismissed", reviewed_by: user, reviewed_at: Time.current)
  end

  private

  def order_pair
    return if book_id.nil? || duplicate_id.nil? || book_id < duplicate_id

    self.book_id, self.duplicate_id = duplicate_id, book_id
  end

  def different_books
    errors.add(:duplicate_id, "must be a different book") if book_id.present? && book_id == duplicate_id
  end
end
