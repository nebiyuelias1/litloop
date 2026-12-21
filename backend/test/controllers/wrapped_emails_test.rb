require "test_helper"

class WrappedEmailsTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers
  include ActionMailer::TestHelper

  setup do
    travel_to Time.utc(2026, 12, 18, 12)
    @club = book_clubs(:one)
    [ 3, 4 ].each do |month|
      BookRead.new(book: Book.create!(title: "Book #{month}", author: "Someone", page_count: 1000), book_club: @club,
        host: users(:one), meetup_time: Time.utc(2026, month, 7), meetup_location: "Cafe").save!(validate: false)
    end
  end

  test "the email has the year's numbers, the link and one-click unsubscribe headers" do
    mail = wrapped_mail

    assert_equal "Your 2026 with #{@club.name}", mail.subject
    [ mail.html_part, mail.text_part ].each do |part|
      assert_match "2,000", part.body.to_s
      assert_match "/book_clubs/#{@club.id}/wrapped/2026", part.body.to_s
      assert_match "/email_preferences/", part.body.to_s
    end
    assert_match %r{\A<http.*/email_preferences/.*>\z}, mail["List-Unsubscribe"].unparsed_value
    assert_equal "List-Unsubscribe=One-Click", mail["List-Unsubscribe-Post"].unparsed_value
  end

  test "the email is in the member's language" do
    I18n.available_locales.without(:en).each do |locale|
      users(:one).update!(locale: locale.to_s)
      mail = wrapped_mail
      assert_equal I18n.t("wrapped_email.subject", locale: locale, year: 2026, club: @club.name), mail.subject
      assert_match "locale=#{locale}", mail.text_part.decoded
      assert_no_match(/translation missing/i, mail.html_part.decoded)
    end
  end

  test "opening the unsubscribe link changes nothing; posting does, signed out" do
    path = email_preferences_path(users(:two).signed_id(purpose: :wrapped_emails))

    get path
    assert_response :success
    assert users(:two).reload.wrapped_emails?

    with_forgery_protection { post path, params: { "List-Unsubscribe" => "One-Click" } }
    assert_response :success
    assert_not users(:two).reload.wrapped_emails?

    delete path
    assert users(:two).reload.wrapped_emails?
  end

  test "a made-up unsubscribe link is refused" do
    post email_preferences_path("nope")
    assert_redirected_to root_path
    post email_preferences_path(users(:two).signed_id(purpose: :other))
    assert_redirected_to root_path
    assert users(:two).reload.wrapped_emails?
  end

  test "an admin turns sending on and sends only themselves a test" do
    sign_in users(:one)
    get admin_wrapped_emails_path
    assert_response :success
    assert_select "td", @club.name
    assert_select "strong", "Sending is off."

    assert_emails(1) { post test_admin_wrapped_emails_path, params: { book_club_id: @club.id } }
    assert_equal [ users(:one).email ], ActionMailer::Base.deliveries.last.to
    assert_equal 0, WrappedDelivery.count

    patch admin_wrapped_emails_path, params: { enabled: "1" }
    assert AppSetting.enabled?(AppSetting::WRAPPED_EMAILS)
    get admin_book_club_path(@club)
    assert_select "a[href=?]", admin_wrapped_emails_path
  end

  test "only admins reach the switch" do
    sign_in users(:two)
    patch admin_wrapped_emails_path, params: { enabled: "1" }
    assert_redirected_to root_path
    assert_not AppSetting.enabled?(AppSetting::WRAPPED_EMAILS)
  end

  private

  def wrapped_mail
    UserMailer.with(user: users(:one), book_club: @club, year: 2026).club_wrapped.deliver_now
  end

  def with_forgery_protection
    ActionController::Base.allow_forgery_protection = true
    yield
  ensure
    ActionController::Base.allow_forgery_protection = false
  end
end
