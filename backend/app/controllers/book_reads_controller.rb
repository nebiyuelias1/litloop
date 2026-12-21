class BookReadsController < ApplicationController
  before_action :authenticate_user!, except: [ :index, :show ]
  before_action :set_book_club
  before_action :set_book_read, only: [ :show, :edit, :update, :finalize, :select_book, :draw ]
  before_action -> { authorize_club_owner!(@book_club) }, only: [ :new, :create, :edit, :update, :finalize, :select_book, :draw ]
  before_action :set_poll_to_finalize, only: [ :finalize, :select_book, :draw ]

  def index
    @tab = params[:tab] || "upcoming"
    @reads = if @tab == "past"
      @book_club.book_reads.includes(:book, :poll, :book_swap).where("meetup_time < ?", Time.current).order(meetup_time: :desc)
    else
      @book_club.book_reads.includes(:book, :poll, :book_swap).where("meetup_time >= ?", Time.current).order(meetup_time: :asc)
    end
  end

  def show
    @private_info_visible = @book_club.private_info_visible_to?(current_user)

    if @private_info_visible
      discussion_questions = @book_read.discussion_questions.includes(:question_translations)
      if user_signed_in? && @book_club.owner == current_user
        @discussion_questions = discussion_questions.order(:position)
      else
        @discussion_questions = discussion_questions.revealed
        if user_signed_in?
          @discussion_questions = @discussion_questions.or(discussion_questions.where(user: current_user))
        end
        @discussion_questions = @discussion_questions.order(:position)
      end

      @rsvp = @book_read.book_read_rsvps.find_by(user: current_user) if user_signed_in?
      @rsvp_users = @book_read.book_read_rsvps.going.includes(user: { photo_attachment: :blob }).map(&:user)
      @waitlisted_count = @book_read.book_read_rsvps.waitlisted.count
      @rsvp_records = @book_read.book_read_rsvps.includes(user: { photo_attachment: :blob }).order(created_at: :asc)
    else
      @discussion_questions = DiscussionQuestion.none
      @rsvp = nil
      @rsvp_users = []
      @waitlisted_count = 0
      @rsvp_records = []
    end

    draft_content = if user_signed_in?
      session.delete(:discussion_question_draft)
    else
      session[:discussion_question_draft]
    end
    @new_discussion_question = DiscussionQuestion.new(content: draft_content)
  end

  def new
    @book_read = @book_club.book_reads.build(host: current_user)
  end

  def edit
  end

  def create
    @book_read = @book_club.book_reads.build(book_read_params.merge(host: current_user))

    case params[:selection_type]
    when "book"
      @book_read.poll = nil
      @book_read.book_swap = nil
    when "poll"
      @book_read.book_id = nil
      @book_read.book_swap = nil
    when "swap"
      @book_read.book_id = nil
      @book_read.poll = nil
      @book_read.build_book_swap if @book_read.book_swap.nil?
    end

    if @book_read.save
      @rsvp = BookReadRsvp.rsvp!(book_read: @book_read, user: current_user, status: :going)
      # The show page greets the host with the stamped confirmation once.
      redirect_to book_club_book_read_path(@book_club, @book_read), flash: { scheduled: true }
    else
      render :new, status: :unprocessable_content
    end
  end

  def update
    # The session type is chosen at creation and can't be changed by editing,
    # so params[:selection_type] is ignored here.
    clean_params = book_read_params.dup

    case @book_read.selection_type
    when "book"
      clean_params.delete(:poll_attributes)
      clean_params.delete(:book_swap_attributes)
    when "poll"
      clean_params.delete(:book_id)
      clean_params.delete(:book_swap_attributes)
      # Once a poll has picked a book, keep its options and votes unchanged.
      clean_params.delete(:poll_attributes) if @book_read.poll.finalized_at.present?
    when "swap"
      clean_params.delete(:book_id)
      clean_params.delete(:poll_attributes)
    end

    if @book_read.update(clean_params)
      redirect_to book_club_book_read_path(@book_club, @book_read), notice: t("book_read_updated")
    else
      render :edit, status: :unprocessable_content
    end
  end

  def finalize
    @winning_options = @poll.winning_options
  end

  def select_book
    poll_option = @poll.poll_options.find(params[:poll_option_id])

    if @poll.finalize!(poll_option)
      redirect_to book_club_book_read_path(@book_club, @book_read), notice: t("book_read_finalized")
    else
      redirect_to book_club_book_read_path(@book_club, @book_read), alert: t("poll_already_finalized")
    end
  rescue ActiveRecord::RecordInvalid
    @winning_options = @poll.winning_options
    render :finalize, status: :unprocessable_content
  end

  # Settles a tie at random, once.
  def draw
    if (drawn = @poll.draw!)
      redirect_to book_club_book_read_path(@book_club, @book_read),
        notice: t("poll_drawn", option: drawn.book&.title.presence || drawn.content)
    elsif @poll.finalized?
      redirect_to book_club_book_read_path(@book_club, @book_read), alert: t("poll_already_finalized")
    else
      redirect_to finalize_book_club_book_read_path(@book_club, @book_read), alert: t("poll_no_tie")
    end
  end

  private

  # Only a poll whose voting has ended, and that isn't settled yet, can be finalized.
  def set_poll_to_finalize
    @poll = @book_read.poll
    problem =
      if @poll.nil? then "poll_not_found"
      elsif @poll.finalized? then "poll_already_finalized"
      elsif @poll.active? then "poll_still_open"
      end

    redirect_to book_club_book_read_path(@book_club, @book_read), alert: t(problem) if problem
  end

  def set_book_club
    @book_club = BookClub.find(params[:book_club_id])
  end

  def set_book_read
    @book_read = @book_club.book_reads.find(params[:id])
  end

  def book_read_params
    params.require(:book_read).permit(
      :book_id,
      :max_capacity,
      :meetup_time,
      :meetup_location,
      :meetup_place_id,
      :meetup_address,
      poll_attributes: [
        :id, :text, :end_date,
        poll_options_attributes: [ :id, :book_id, :content, :_destroy ]
      ],
      book_swap_attributes: [ :id, :title, :guidelines ]
    )
  end
end
