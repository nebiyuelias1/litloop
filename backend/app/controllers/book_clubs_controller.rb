class BookClubsController < ApplicationController
  before_action :authenticate_user!, except: [ :index, :show, :discover ]
  before_action :set_book_club, only: [ :show, :edit, :update ]
  before_action -> { authorize_club_owner!(@club) }, only: [ :edit, :update ]

  def index
    if turbo_frame_request?
      set_book_clubs
      @clubs = filter_clubs(@clubs)
      @clubs = search_clubs(@clubs) if club_query.present?
      set_page_and_extract_portion_from @clubs
      @total_clubs = @clubs.count if @page.first?
      @next_reads = BookClub.next_reads_for(@page.records)
      @pending_request_ids = pending_request_ids_for(@page.records)

      @next_page = @page.next_param
      @has_next_page = !@page.last?
    end

    respond_to do |format|
      format.html
      format.turbo_stream
    end
  end

  def show
    now = Time.current
    @upcoming_reads = @club.book_reads.includes(:book, :poll, :book_swap).where("meetup_time >= ?", now).order(meetup_time: :asc)
    @current_read = @upcoming_reads.first
    @past_reads = @club.book_reads
      .includes(:book, :book_swap, :host, :discussion_questions, book_read_rsvps: { user: { photo_attachment: :blob } })
      .where("meetup_time < ?", now)
      .order(meetup_time: :desc)
  end

  def new
    @club = BookClub.new
  end

  def create
    @club = current_user.owned_book_clubs.build(club_params)
    if @club.save
      redirect_to book_club_path(@club), notice: "Book Club created successfully."
    else
      render :new, status: :unprocessable_content
    end
  end

  def update
    if @club.update(club_params)
      redirect_to book_club_path(@club), notice: "Book Club updated successfully."
    else
      render :edit, status: :unprocessable_content
    end
  end

  def edit
  end

  def discover
    set_book_clubs
    @clubs = @clubs.limit(50)
    @next_reads = BookClub.next_reads_for(@clubs)
    @pending_request_ids = pending_request_ids_for(@clubs)

    render partial: "home/book_clubs_carousel"
  end

  CLUB_FILTERS = %w[my all upcoming open].freeze
  # "Meeting Soon" = a meetup within this window, so the label stays honest.
  MEETING_SOON_WINDOW = 30.days

  private

  # Active chip on the clubs page. Members with clubs land on their own; visitors
  # and members who have not joined one yet land on all, where they can find one.
  def club_filter
    @club_filter ||= begin
      requested = params[:filter].presence_in(CLUB_FILTERS)
      requested = nil if requested == "my" && !current_user
      requested || (viewer_has_clubs? ? "my" : "all")
    end
  end

  def viewer_has_clubs?
    current_user.present? && (current_user.book_club_members.exists? || current_user.owned_book_clubs.exists?)
  end
  helper_method :club_filter

  def club_query
    @club_query ||= params[:q].to_s.strip.first(100)
  end
  helper_method :club_query

  def filter_clubs(clubs)
    case club_filter
    when "my" then clubs.where(id: @joined_club_ids).or(BookClub.where(owner_id: current_user.id))
    when "upcoming"
      clubs.where(id: BookRead.where(meetup_time: Time.current..MEETING_SOON_WINDOW.from_now).select(:book_club_id))
    when "open" then clubs.public_clubs
    else clubs
    end
  end

  # Name or description contains the query (SQLite LIKE: case-insensitive for ASCII).
  def search_clubs(clubs)
    pattern = "%#{BookClub.sanitize_sql_like(club_query)}%"
    clubs.where("book_clubs.name LIKE :pattern OR book_clubs.description LIKE :pattern", pattern: pattern)
  end

  def set_book_clubs
    # TODO: Filter by city or have search by city, by name, topic mechanism
    @joined_club_ids = current_user ? BookClubMember.where(user_id: current_user.id).pluck(:book_club_id) : []
    @clubs = BookClub.by_relevance.includes(photo_attachment: :blob, members: { photo_attachment: :blob })
  end

  # { club_id => request_id } for the viewer's pending join requests among these clubs.
  def pending_request_ids_for(clubs)
    return {} unless current_user

    MembershipRequest.where(user: current_user, status: :pending, book_club_id: clubs.map(&:id))
      .pluck(:book_club_id, :id).to_h
  end

  def club_params
    params.require(:book_club).permit(:name, :description, :is_private, :application_form_url, :cover_photo, :photo)
  end

  def set_book_club
    @club = BookClub.find(params[:id])
  end
end
