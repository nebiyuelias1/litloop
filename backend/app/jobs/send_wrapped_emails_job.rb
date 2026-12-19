# Runs hourly and emails each club's Wrapped on its day (see WrappedMailing),
# once an admin has turned the emails on (/admin/wrapped_emails).
class SendWrappedEmailsJob < ApplicationJob
  queue_as :default

  def perform(now = Time.current)
    return unless AppSetting.enabled?(AppSetting::WRAPPED_EMAILS)

    BookClub.find_each do |club|
      mailing = WrappedMailing.new(club, now: now)
      mailing.deliver if mailing.due?
    end
  end
end
