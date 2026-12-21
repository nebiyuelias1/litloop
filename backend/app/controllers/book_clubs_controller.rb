class BookClubsController < ApplicationController
  before_action :authenticate_user!, except: [ :index, :show, :discover ]
  before_action :set_book_club, only: [ :show, :edit, :update ]
  before_action -> { authorize_club_owner!(@club) }, only: [ :edit, :update ]

  def index
    if turbo_frame_request?
      set_book_clubs
      is_my_clubs_filter_active = params["filter"] != "all" && current_user.present? &&
        !BookClub.place_filter?(country: params[:country], city: params[:city])
      if is_my_clubs_filter_active
        @clubs = @clubs.where(id: @joined_club_ids).or(BookClub.where(owner_id: current_user.id))
      end
      @clubs = @clubs.in_country(params[:country]).located_in(params[:city])
      set_page_and_extract_portion_from @clubs

      @next_page = @page.next_param
      @has_next_page = !@page.last?
    else
      @next_page = 1
      @has_next_page = true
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
    @insights_years = ClubStats.years_for(@club, now: now)
    @insights_year = params[:period].to_s.to_i.presence_in(@insights_years)
    @club_stats = ClubStats.new(@club, year: @insights_year, viewer: current_user, now: now)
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

    render partial: "home/book_clubs_carousel"
  end

  private

  def set_book_clubs
    # TODO: Search by name or topic (the index filters by city via located_in)
    @joined_club_ids = current_user ? BookClubMember.where(user_id: current_user.id).pluck(:book_club_id) : []
    @clubs = BookClub.by_relevance.includes(members: { photo_attachment: :blob })
  end

  def club_params
    params.require(:book_club).permit(:name, :description, :city, :online, :is_private, :application_form_url, :cover_photo, :photo)
  end

  def set_book_club
    @club = BookClub.find(params[:id])
  end
end
