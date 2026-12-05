class BookClubsController < ApplicationController
  before_action :authenticate_user!, except: [ :index, :show, :discover ]
  before_action :set_book_club, only: [ :show, :edit, :update ]
  before_action -> { authorize_club_owner!(@club) }, only: [ :edit, :update ]

  def index
    if turbo_frame_request?
      set_book_clubs
      is_my_clubs_filter_active = params["filter"] != "all" && current_user.present?
      if is_my_clubs_filter_active
        @clubs = @clubs.where(id: @joined_club_ids).or(BookClub.where(owner_id: current_user.id))
      end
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
      .includes(:book, :book_swap, :host, :discussion_questions, book_read_rsvps: :user)
      .where("meetup_time < ?", now)
      .order(meetup_time: :desc)

    if @club.private_info_visible_to?(current_user)
      page_size = BookClubMember::DIALOG_PAGE_SIZE
      rows = @club.book_club_members.includes(:user).ordered_for(@club).limit(page_size + 1).to_a
      @members = rows.first(page_size)
      @members_count = @club.book_club_members.count
      @members_next_page = rows.size > page_size ? 2 : nil
      @current_user_is_admin = user_signed_in? && @club.book_club_members.exists?(user: current_user, role: :admin)
      @current_user_is_owner = user_signed_in? && @club.owner_id == current_user.id
      @pending_membership_requests = @current_user_is_owner ? @club.pending_membership_requests.to_a : []
    end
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
    # TODO: Filter by city or have search by city, by name, topic mechanism
    @joined_club_ids = current_user ? BookClubMember.where(user_id: current_user.id).pluck(:book_club_id) : []
    @clubs = BookClub.by_relevance
  end

  def club_params
    params.require(:book_club).permit(:name, :description, :is_private, :application_form_url, :cover_photo, :photo)
  end

  def set_book_club
    @club = BookClub.find(params[:id])
  end
end
