class Review < ApplicationRecord
  # books.reviews_count counts top-level reviews only; replies are part of a
  # review's thread, not reviews of the book. Rails' counter_cache can't be
  # conditional, so the counter is maintained by the callbacks below.
  belongs_to :book
  belongs_to :user
  belongs_to :parent, class_name: "Review", optional: true
  has_many :replies, class_name: "Review", foreign_key: :parent_id, dependent: :destroy
  has_many :review_likes, dependent: :destroy

  validates :body, presence: true

  validate :parent_is_not_self

  after_create :increment_book_reviews_count, if: :top_level?
  after_destroy :decrement_book_reviews_count, if: :top_level?

  def top_level?
    parent_id.nil?
  end

  private

  def parent_is_not_self
    if parent_id.present? && parent_id == id
      errors.add(:parent_id, "cannot reference the review itself")
    end
  end

  def increment_book_reviews_count
    Book.update_counters(book_id, reviews_count: 1)
  end

  def decrement_book_reviews_count
    Book.update_counters(book_id, reviews_count: -1)
  end
end
