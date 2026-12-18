# A member's Wrapped email for one club and year, so it's only sent once.
class WrappedDelivery < ApplicationRecord
  CLAIM_LEASE = 10.minutes

  belongs_to :user
  belongs_to :book_club

  scope :sent, -> { where.not(sent_at: nil) }

  # The delivery if this caller may send it now; nil when it was already sent
  # or another run is sending it. A claim left by a crash expires.
  def self.claim(user:, book_club:, year:)
    delivery = create_or_find_by!(user: user, book_club: book_club, year: year)
    claimed = where(id: delivery.id, sent_at: nil)
      .where("claimed_at IS NULL OR claimed_at < ?", CLAIM_LEASE.ago)
      .update_all(claimed_at: Time.current)
    delivery.reload if claimed == 1 # with the claim, so releasing it is saved
  end
end
