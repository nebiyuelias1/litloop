module Admin
  # Turns the yearly Wrapped emails on and off, and sends the admin a test.
  class WrappedEmailsController < Admin::ApplicationController
    def show
      @enabled = AppSetting.enabled?(AppSetting::WRAPPED_EMAILS)
      @mailings = BookClub.order(:name).map { |club| WrappedMailing.new(club) }.select(&:available?).sort_by(&:planned_on)
    end

    def update
      enabled = params[:enabled] == "1"
      AppSetting.set(AppSetting::WRAPPED_EMAILS, enabled)
      redirect_to admin_wrapped_emails_path, notice: "Wrapped emails are now #{enabled ? "on" : "off"}."
    end

    # Only ever to the admin who asks, and not counted as their real one.
    def test
      mailing = WrappedMailing.new(BookClub.find(params[:book_club_id]))
      UserMailer.with(user: current_user, book_club: mailing.club, year: mailing.year, test: true).club_wrapped.deliver_now
      redirect_to admin_wrapped_emails_path, notice: "Test sent to #{current_user.email}."
    rescue ActiveRecord::RecordNotFound
      raise
    rescue => e
      redirect_to admin_wrapped_emails_path, alert: "The test couldn't be sent: #{e.message}"
    end
  end
end
