class BookClubMembersController < ApplicationController
  before_action :store_return_location!, unless: :user_signed_in?, except: [ :index ]
  before_action :authenticate_user!, except: [ :index ]
  before_action :set_book_club
  before_action :require_admin, only: [ :update, :destroy ]

  def index
    unless @book_club.private_info_visible_to?(current_user)
      respond_to do |format|
        format.turbo_stream { head :forbidden }
        format.html { redirect_to @book_club, alert: t("book_clubs.members_dialog.not_authorized") }
      end
      return
    end

    page_number = params[:page].to_s.to_i.clamp(1, 10_000)
    page_size = BookClubMember::DIALOG_PAGE_SIZE
    offset = (page_number - 1) * page_size
    rows = @book_club.book_club_members.includes(:user).ordered_for(@book_club).offset(offset).limit(page_size + 1).to_a

    @members = rows.first(page_size)
    @next_page = rows.size > page_size ? page_number + 1 : nil
    @current_user_is_admin = user_signed_in? && @book_club.book_club_members.exists?(user: current_user, role: :admin)

    respond_to do |format|
      format.turbo_stream
      format.html { redirect_to @book_club }
    end
  end

  def create
    @membership = @book_club.book_club_members.find_or_initialize_by(user: current_user)

    if @membership.persisted? && @book_club.owner == current_user
      respond_to do |format|
        format.json { render json: { error: "Club owners cannot leave their own club." }, status: :forbidden }
        format.html { redirect_to @book_club, alert: "Club owners cannot leave their own club." }
        format.turbo_stream { flash.now[:alert] = "Club owners cannot leave their own club." }
      end
      return
    elsif @membership.persisted?
      @membership.destroy
      @status = "left"
      @count = @book_club.reload.book_club_members_count
    elsif @book_club.is_private
      respond_to do |format|
        format.json { render json: { error: "This is a private club. Submit a join request first." }, status: :forbidden }
        format.html { redirect_to @book_club, alert: "This is a private club. Submit a join request first." }
        format.turbo_stream { flash.now[:alert] = "This is a private club. Submit a join request first." }
      end
      return
    elsif @membership.save
      @status = "joined"
      @count = @book_club.reload.book_club_members_count
    else
      respond_to do |format|
        format.json { render json: { error: "Could not update membership" }, status: :unprocessable_content }
        format.html { redirect_back_or_to(@book_club, alert: "Could not update membership") }
      end
      return
    end

    respond_to do |format|
      format.json { render json: { status: @status, count: @count } }
      format.html { redirect_back_or_to(@book_club) }
      format.turbo_stream
    end
  end

  def update
    @membership = @book_club.book_club_members.find(params[:id])

    if @membership.user_id == @book_club.owner_id
      respond_to do |format|
        format.html { redirect_to @book_club, alert: "Cannot change the role of the club owner." }
        format.turbo_stream { flash.now[:alert] = "Cannot change the role of the club owner." }
      end
      return
    end

    if @membership.update(role: params[:role])
      respond_to do |format|
        format.html { redirect_to @book_club, notice: "Membership updated." }
        format.turbo_stream { flash.now[:notice] = "Membership updated." }
      end
    else
      respond_to do |format|
        format.html { redirect_to @book_club, alert: "Could not update membership." }
        format.turbo_stream { flash.now[:alert] = "Could not update membership." }
      end
    end
  end

  def destroy
    @membership = @book_club.book_club_members.find(params[:id])

    if @membership.user_id == @book_club.owner_id
      respond_to do |format|
        format.html { redirect_to @book_club, alert: "Cannot remove the club owner." }
        format.turbo_stream { flash.now[:alert] = "Cannot remove the club owner." }
      end
      return
    end

    @membership.destroy
    respond_to do |format|
      format.html { redirect_to @book_club, notice: "Member removed." }
      format.turbo_stream { flash.now[:notice] = "Member removed." }
    end
  end

  private

  def set_book_club
    @book_club = BookClub.find(params[:book_club_id])
  end

  def require_admin
    unless @book_club.book_club_members.exists?(user: current_user, role: :admin)
      redirect_to @book_club, alert: "You do not have permission to do that."
    end
  end

  def store_return_location!
    store_location_for(:user, request.referer || book_club_path(params[:book_club_id]))
  end
end
