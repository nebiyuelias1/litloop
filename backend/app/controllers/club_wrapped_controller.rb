# A club's year in review as a full-screen story (see ClubWrapped).
class ClubWrappedController < ApplicationController
  def show
    @club = BookClub.find(params[:book_club_id])
    unless @club.private_info_visible_to?(current_user)
      # Members who come from the email may be signed out: bring them back here.
      unless user_signed_in?
        store_location_for(:user, request.fullpath)
        return redirect_to new_user_session_path, alert: t("club_wrapped.members_only")
      end
      return redirect_to book_club_path(@club), alert: t("club_wrapped.members_only")
    end

    @wrapped = ClubWrapped.new(@club, params[:year].to_i, viewer: current_user)
    unless @wrapped.available?
      redirect_to book_club_path(@club, tab: "insights"), alert: t("club_wrapped.not_available", year: params[:year])
    end
  end
end
