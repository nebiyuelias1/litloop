require "test_helper"

# The list / calendar switch on a member's Reads tab.
class ReadsCalendarViewsTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  setup do
    @read = book_reads(:one)
    @read.update_column(:meetup_time, Time.zone.local(2031, 3, 14, 18, 30))
  end

  test "a member's Reads tab has a calendar of the meets they host or join" do
    sign_in users(:two)
    get user_path(@read.host, tab: "reads", view: "calendar", year: 2031, grain: "day")

    assert_response :success
    assert_select "turbo-frame#profile-reads [data-controller=reads-calendar]"
    assert_select "[data-date=?]", "2031-03-14"
  end

  test "the calendar lists by default and leaves out private clubs the viewer can't see" do
    secret = BookClub.create!(name: "Secret Circle", owner: @read.host, is_private: true,
                              application_form_url: "https://example.com/apply")
    hidden = BookRead.create!(book_club: secret, host: @read.host, book: books(:two),
                              meetup_time: 2.days.from_now, meetup_location: "Hidden Room")
    hidden.update_column(:meetup_time, Time.zone.local(2031, 3, 20, 18, 0))

    sign_in users(:three)
    get user_path(@read.host, tab: "reads")
    assert_select "turbo-frame#profile-reads [data-controller=reads-calendar]", count: 0

    get user_path(@read.host, tab: "reads", view: "calendar", year: 2031, grain: "day")
    assert_select "[data-date=?]", "2031-03-14"
    assert_select "[data-date=?]", "2031-03-20", count: 0
    assert_not_includes response.body, "Hidden Room"
  end
end
