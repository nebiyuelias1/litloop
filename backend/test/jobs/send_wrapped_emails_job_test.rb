require "test_helper"

class SendWrappedEmailsJobTest < ActiveJob::TestCase
  include ActionMailer::TestHelper

  TAIPEI = ActiveSupport::TimeZone["Asia/Taipei"]

  setup do
    BookRead.update_all(meetup_time: Time.utc(2024, 1, 1))
    @club = book_clubs(:one)
    BookClubMember.create!(user: users(:two), book_club: @club)
    meetup(3, 7)
    meetup(4, 4)
    AppSetting.set(AppSetting::WRAPPED_EMAILS, true)
  end

  test "sends at midnight in Taipei on the day of a December meetup, once" do
    meetup(12, 19, 14)

    assert_emails(0) { run_at(12, 18, 23) }
    assert_emails(2) { run_at(12, 19, 0) }
    assert_equal [ users(:one).email, users(:two).email ].sort, ActionMailer::Base.deliveries.last(2).flat_map(&:to).sort
    assert_emails(0) { run_at(12, 19, 1) }
    assert_emails(0) { run_at(12, 28, 0) }
  end

  test "a late start still sends, but not days after" do
    meetup(12, 10)
    assert_emails(0) { run_at(12, 19, 0) }

    meetup(12, 19)
    assert_emails(2) { run_at(12, 20, 9) }
  end

  test "a club without a December meetup gets it on the 28th" do
    assert_emails(0) { run_at(12, 27, 23) }
    assert_emails(2) { run_at(12, 28, 0) }
  end

  test "a meetup after the 28th is waited for, and New Year still counts for last year" do
    meetup(12, 31, 19)
    assert_emails(0) { run_at(12, 30, 12) }
    assert_emails(2) { SendWrappedEmailsJob.perform_now(TAIPEI.local(2027, 1, 1, 9)) }
    assert_equal [ 2026 ], WrappedDelivery.distinct.pluck(:year)
  end

  test "sends nothing while switched off, or without two past meetups" do
    AppSetting.set(AppSetting::WRAPPED_EMAILS, false)
    assert_emails(0) { run_at(12, 28, 0) }

    AppSetting.set(AppSetting::WRAPPED_EMAILS, true)
    BookRead.where(book_club: @club).last.destroy!
    assert_emails(0) { run_at(12, 28, 0) }
  end

  test "skips members who opted out, are unconfirmed or have a stand-in address" do
    users(:two).update_columns(wrapped_emails: false)
    { "123@telegram.com" => Time.current, "new@example.com" => nil }.each do |email, confirmed_at|
      user = User.new(name: "N", email: email, password: "password123", confirmed_at: confirmed_at)
      user.skip_confirmation_notification!
      user.save!
      BookClubMember.create!(user: user, book_club: @club)
    end

    assert_emails(1) { run_at(12, 28, 0) }
    assert_equal [ users(:one).email ], ActionMailer::Base.deliveries.last.to
  end

  test "one failure doesn't stop the rest, and is retried" do
    User.where(id: users(:two).id).update_all(locale: "xx") # breaks only their email

    assert_emails(1) { run_at(12, 28, 0) }
    assert_nil WrappedDelivery.find_by(user: users(:two)).sent_at

    User.where(id: users(:two).id).update_all(locale: "am")
    assert_emails(1) { run_at(12, 28, 1) }
  end

  private

  def run_at(month, day, hour) = SendWrappedEmailsJob.perform_now(TAIPEI.local(2026, month, day, hour))

  def meetup(month, day, hour = 18)
    BookRead.new(book: Book.create!(title: "Book #{month}-#{day}", author: "Someone", page_count: 100), book_club: @club,
      host: users(:one), meetup_time: TAIPEI.local(2026, month, day, hour), meetup_location: "Cafe").save!(validate: false)
  end
end
