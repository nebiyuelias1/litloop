class UsersController < ApplicationController
  before_action :authenticate_user!
  before_action :set_user

  TABS = %w[clubs reads reviews].freeze
  READS_PAGE_SIZE = 10
  REVIEWS_PAGE_SIZE = 10

  # /profile shows your own profile; /users/:id shows anyone's. Private clubs,
  # and reads in them, only appear when the viewer can see that club.
  def show
    @tab = TABS.include?(params[:tab]) ? params[:tab] : TABS.first
    @scores = @user.ratings.pluck(:book_id, :score).to_h

    @clubs = visible_clubs.where(id: memberships.keys).includes(photo_attachment: :blob).order(:name)
    @memberships = memberships
    @next_reads = next_reads_for(@clubs)

    @upcoming_reads = reads_scope.where(meetup_time: Time.current..).order(:meetup_time).includes(:book, :poll, :book_swap, book_club: { photo_attachment: :blob }).to_a
    @past_reads_count = past_reads.count
    @past_reads_page = past_reads_page(1)
    @reads_count = @upcoming_reads.size + @past_reads_count
    @reads_view = params[:view] == "calendar" ? "calendar" : "list"
    @reads_calendar = ReadsCalendar.new(year: ReadsCalendar.parse_year(params[:year]), grain: params[:grain], scope: reads_scope) if @reads_view == "calendar"

    @shared_clubs = @own ? [] : @clubs.select { |club| viewer_club_ids.include?(club.id) }

    @reviews_count = top_level_reviews.count
    @rated_count = @scores.size
    @reviews_page = page_of(top_level_reviews, 1, REVIEWS_PAGE_SIZE)
  end

  # Next page of past club reads, loaded into the "Show more" frame.
  def reads
    scores = @user.ratings.pluck(:book_id, :score).to_h
    render partial: "users/past_reads_page", locals: { page: past_reads_page(current_page), scores: scores, user: @user }
  end

  # Next page of reviews, loaded into the "Show more" frame.
  def reviews
    scores = @user.ratings.pluck(:book_id, :score).to_h
    render partial: "users/reviews_page", locals: { page: page_of(top_level_reviews, current_page, REVIEWS_PAGE_SIZE), scores: scores, user: @user }
  end

  private

  Page = Struct.new(:items, :number, :next_number, :extras, keyword_init: true)
  Membership = Struct.new(:role, :joined_at, keyword_init: true)

  def set_user
    @user = params[:id] ? User.find(params[:id]) : current_user
    @own = @user == current_user
  end

  def current_page
    [ params[:page].to_i, 1 ].max
  end

  def visible_clubs
    @visible_clubs ||= BookClub.visible_to(current_user)
  end

  # Works for both an Array and a relation; asks for one extra row to know
  # whether another page exists.
  def page_of(collection, number, size)
    offset = (number - 1) * size
    rows = collection.is_a?(Array) ? collection[offset, size + 1].to_a : collection.offset(offset).limit(size + 1).to_a
    Page.new(items: rows.first(size), number: number, next_number: rows.size > size ? number + 1 : nil)
  end

  # { club_id => Membership(role: :owner | :admin | :member, joined_at:) }
  def memberships
    @memberships_by_club ||= begin
      rows = BookClubMember.where(user: @user).pluck(:book_club_id, :role, :created_at)
      by_club = rows.to_h { |id, role, at| [ id, Membership.new(role: role.to_sym, joined_at: at) ] }
      @user.owned_book_clubs.pluck(:id, :created_at).each do |id, at|
        by_club[id] = Membership.new(role: :owner, joined_at: by_club[id]&.joined_at || at)
      end
      by_club
    end
  end

  # { club_id => BookRead } for each club's next scheduled meetup.
  def next_reads_for(clubs)
    BookRead.where(book_club_id: clubs.map(&:id), meetup_time: Time.current..)
      .includes(:book, :poll, :book_swap).order(:meetup_time)
      .group_by(&:book_club_id).transform_values(&:first)
  end

  # Reads in clubs the viewer can see that this user hosted or said they'd go to.
  def reads_scope
    in_visible = BookRead.where(book_club_id: visible_clubs.select(:id))
    going = BookReadRsvp.where(user: @user, status: :going).select(:book_read_id)
    in_visible.where(id: going).or(in_visible.where(host_id: @user.id))
  end

  def past_reads
    reads_scope.where(meetup_time: ...Time.current)
  end

  def past_reads_page(number)
    page = page_of(
      past_reads.order(meetup_time: :desc).includes(:book, :poll, :book_swap, book_club: { photo_attachment: :blob }),
      number, READS_PAGE_SIZE
    )
    page.extras = BookReadRsvp.where(book_read_id: page.items.map(&:id), status: :going).group(:book_read_id).count
    page
  end

  # Clubs the signed-in viewer belongs to or owns.
  def viewer_club_ids
    @viewer_club_ids ||= BookClubMember.where(user: current_user).pluck(:book_club_id) | current_user.owned_book_clubs.pluck(:id)
  end

  def top_level_reviews
    @user.reviews.where(parent_id: nil).includes(:book).order(created_at: :desc)
  end
end
