class UsersController < ApplicationController
  before_action :authenticate_user!

  SHELF_LIMIT = 12
  REVIEWS_LIMIT = 5

  # /profile shows your own profile; /users/:id shows anyone's. Private clubs,
  # and reads in them, only appear when the viewer can see that club.
  def show
    @user = params[:id] ? User.find(params[:id]) : current_user
    @own = @user == current_user

    visible_clubs = BookClub.visible_to(current_user)
    @clubs = visible_clubs.where(id: club_ids_for(@user)).order(:name)

    @reviews_count = @user.reviews.where(parent_id: nil).count
    @reviews = @user.reviews.where(parent_id: nil).includes(:book).order(created_at: :desc).limit(REVIEWS_LIMIT)
    @scores = @user.ratings.pluck(:book_id, :score).to_h
    @shelf = shelf_for(@user, visible_clubs)
  end

  private

  def club_ids_for(user)
    BookClubMember.where(user: user).pluck(:book_club_id) | user.owned_book_clubs.pluck(:id)
  end

  # Books the user rated or met up to discuss, most recent first.
  def shelf_for(user, visible_clubs)
    rated = user.ratings.includes(:book).map { |rating| [ rating.book, rating.updated_at ] }
    attended = BookRead
      .joins(:book_read_rsvps)
      .where(book_read_rsvps: { user_id: user.id, status: :going })
      .where(book_club_id: visible_clubs.select(:id))
      .where(meetup_time: ...Time.current)
      .where.not(book_id: nil)
      .includes(:book)
      .map { |read| [ read.book, read.meetup_time ] }

    (rated + attended)
      .select(&:first)
      .sort_by { |_, at| -at.to_i }
      .uniq { |book, _| book.id }
      .first(SHELF_LIMIT)
      .map(&:first)
  end
end
