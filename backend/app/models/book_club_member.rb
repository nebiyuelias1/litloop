class BookClubMember < ApplicationRecord
  DIALOG_PAGE_SIZE = 20

  belongs_to :user
  belongs_to :book_club, counter_cache: true

  enum :role, { member: 0, admin: 1 }

  scope :ordered_for, ->(club) {
    if club.owner_id.present?
      owner_sql = sanitize_sql_array([ "CASE WHEN book_club_members.user_id = ? THEN 0 ELSE 1 END ASC", club.owner_id ])
      order(Arel.sql(owner_sql), role: :desc, created_at: :asc, id: :asc)
    else
      order(role: :desc, created_at: :asc, id: :asc)
    end
  }

  validates :user_id, uniqueness: { scope: :book_club_id, message: "is already a member of this book club" }
end
