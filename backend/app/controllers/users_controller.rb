class UsersController < ApplicationController
  before_action :authenticate_user!
  before_action :set_user

  TABS = %w[clubs reads reviews].freeze
  READS_PAGE_SIZE = 10
  REVIEWS_PAGE_SIZE = 10

  # /profile shows your own profile; /users/:id shows anyone's. Private clubs,
  # and reads in them, only appear when the viewer can see that club.
  def show
    @now = Time.current
    @tab = TABS.include?(params[:tab]) ? params[:tab] : TABS.first
    @scores = @user.ratings.pluck(:book_id, :score).to_h

    @clubs = visible_clubs.where(id: memberships.keys).includes(photo_attachment: :blob).order(:name)
    @memberships = memberships
    @next_reads = next_reads_for(@clubs)

    @reads_count = reads_scope.count
    if params[:view] == "calendar"
      # The calendar loads its own year of reads; the list's queries aren't needed.
      @reads_calendar = ReadsCalendar.new(year: ReadsCalendar.parse_year(params[:year]), grain: params[:grain], scope: reads_scope)
    else
      @upcoming_reads = reads_scope.where(meetup_time: @now..).order(:meetup_time, :id).includes(:book, :poll, :book_swap, book_club: { photo_attachment: :blob }).to_a
      @past_reads_page = past_reads_page(1)
    end

    @shared_clubs = @own ? [] : @clubs.select { |club| viewer_club_ids.include?(club.id) }

    @reviews_count = top_level_reviews.count
    @rated_count = @scores.size
    @reviews_page = page_of(top_level_reviews, 1, REVIEWS_PAGE_SIZE)
  end

  # Next page of past club reads, loaded into the "Show more" frame. Opened
  # directly (new tab, refresh) it would be a bare fragment, so send those to the tab.
  def reads
    return redirect_to(profile_url_for(tab: "reads")) unless turbo_frame_request?

    page = past_reads_page(current_page)
    render partial: "users/past_reads_page", locals: { page: page, scores: scores_for(page), user: @user }
  end

  # Next page of reviews, loaded into the "Show more" frame (see #reads).
  def reviews
    return redirect_to(profile_url_for(tab: "reviews")) unless turbo_frame_request?

    page = page_of(top_level_reviews, current_page, REVIEWS_PAGE_SIZE)
    render partial: "users/reviews_page", locals: { page: page, scores: scores_for(page), user: @user }
  end

  private

  Page = Struct.new(:items, :number, :next_number, :extras, keyword_init: true)
  Membership = Struct.new(:role, :joined_at, keyword_init: true)

  def set_user
    @user = params[:id] ? User.find(params[:id]) : current_user
    @own = @user == current_user
  end

  # The member's ratings for just the books on this page.
  def scores_for(page)
    @user.ratings.where(book_id: page.items.map(&:book_id)).pluck(:book_id, :score).to_h
  end

  # Tolerates junk like ?page[]=2 (an Array) by reading it as text first.
  def current_page
    [ params[:page].to_s.to_i, 1 ].max
  end

  # Your own profile stays on /profile; anyone else's on /users/:id.
  def profile_url_for(**query)
    @own ? profile_path(query) : user_path(@user, query)
  end
  helper_method :profile_url_for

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
    BookRead.where(book_club_id: clubs.map(&:id), meetup_time: @now..)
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
    reads_scope.where(meetup_time: ...(@now || Time.current))
  end

  def past_reads_page(number)
    page = page_of(
      past_reads.order(meetup_time: :desc, id: :desc).includes(:book, :poll, :book_swap, book_club: { photo_attachment: :blob }),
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
    @user.reviews.where(parent_id: nil).includes(:book).order(created_at: :desc, id: :desc)
  end
end
