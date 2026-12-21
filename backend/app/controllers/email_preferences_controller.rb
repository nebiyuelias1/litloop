# The unsubscribe link in Wrapped emails. Works signed out: the signed token
# says whose preference it is. Opening the link changes nothing, as mail
# scanners open links too.
class EmailPreferencesController < ApplicationController
  # Mail apps' one-click unsubscribe (RFC 8058) posts here without a session.
  skip_forgery_protection only: :create

  before_action :find_user

  def show
  end

  def create
    @user.update_column(:wrapped_emails, false)
    render :show
  end

  def destroy
    @user.update_column(:wrapped_emails, true)
    render :show
  end

  private

  def find_user
    @user = User.find_signed(params[:token], purpose: :wrapped_emails)
    redirect_to root_path, alert: t("email_preferences.invalid") unless @user
  end
end
