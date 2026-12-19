# frozen_string_literal: true

# When and to whom a club's Wrapped is emailed.
#
# It goes out at midnight on the day of a December meetup. A club with no
# December meetup left gets it from December 28. Each member gets one per club
# and year, whichever day comes first. Days last a little longer than a day,
# so a failed or late send is retried.
class WrappedMailing
  # Clubs have no time zone of their own; most meet in Taiwan.
  ZONE = "Asia/Taipei"
  FALLBACK_DAY = 28
  RETRY_DAYS = 2
  LAST_DAY_IN_JANUARY = 3

  attr_reader :club, :year

  def self.in_zone(&) = Time.use_zone(ZONE, &)

  def initialize(club, now: Time.current)
    @club = club
    @now = now
    @today = now.in_time_zone(ZONE).to_date
    @year = @today.month == 1 ? @today.year - 1 : @today.year
  end

  def due?
    in_season? && (meetup_day? || fallback_day?) && available?
  end

  # The day the next send is planned for.
  def planned_on
    meetup_days.find { |day| day + RETRY_DAYS >= @today } || Date.new(year, 12, FALLBACK_DAY)
  end

  def available?
    self.class.in_zone { ClubWrapped.available?(club, year, now: @now) }
  end

  # Members (and the owner) with an address that works, who didn't opt out.
  def recipients
    User.where(id: club.book_club_members.select(:user_id)).or(User.where(id: club.owner_id))
      .where(wrapped_emails: true).where.not(confirmed_at: nil)
      .select(&:real_email?)
  end

  def sent_count
    WrappedDelivery.sent.where(book_club: club, year: year).count
  end

  # Sends to everyone who hasn't had it yet. One failure doesn't stop the
  # rest; the next run tries it again.
  def deliver
    recipients.each do |user|
      delivery = WrappedDelivery.claim(user: user, book_club: club, year: year) or next

      begin
        UserMailer.with(user: user, book_club: club, year: year).club_wrapped.deliver_now
        delivery.update!(sent_at: Time.current)
      rescue => e
        Rails.logger.error("Wrapped email failed for user #{user.id}, club #{club.id}: #{e.class}: #{e.message}")
        delivery.update!(claimed_at: nil)
      end
    end
  end

  private

  def in_season?
    @today.month == 12 || (@today.month == 1 && @today.day <= LAST_DAY_IN_JANUARY)
  end

  def meetup_day?
    meetup_days.any? { |day| @today.between?(day, day + RETRY_DAYS) }
  end

  # Only once no December meetup is still to come.
  def fallback_day?
    @today >= Date.new(year, 12, FALLBACK_DAY) && meetup_days.none? { |day| day > @today }
  end

  def meetup_days
    @meetup_days ||= begin
      december = Time.find_zone!(ZONE).local(year, 12)
      club.book_reads.where(meetup_time: december...december.next_month)
        .pluck(:meetup_time).map { |time| time.in_time_zone(ZONE).to_date }.uniq.sort
    end
  end
end
