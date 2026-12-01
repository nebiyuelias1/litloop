# books.reviews_count used to be a plain counter_cache that also counted
# replies. Review now counts top-level reviews only; recompute stored counts
# to match.
class RecountBookReviewsWithoutReplies < ActiveRecord::Migration[8.0]
  def up
    recount("reviews.parent_id IS NULL")
  end

  def down
    recount("1 = 1")
  end

  private

  def recount(condition)
    execute <<~SQL
      UPDATE books
      SET reviews_count = (
        SELECT COUNT(*) FROM reviews
        WHERE reviews.book_id = books.id AND #{condition}
      )
    SQL
  end
end
