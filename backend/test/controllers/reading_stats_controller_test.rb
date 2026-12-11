require "test_helper"

class ReadingStatsControllerTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  test "needs a signed-in member" do
    get reading_stats_path
    assert_redirected_to new_user_session_path
  end

  test "invites members without a device to link one" do
    sign_in users(:two)
    get reading_stats_path

    assert_response :success
    assert_select "a[href=?]", link_device_path
    assert_select "p", text: /No finished books yet/
  end

  test "shows streaks, the heatmap, current and finished books" do
    me = users(:one)
    ApiToken.generate!(user: me, name: "Kobo")
    book = ReadingBook.for!(me, "a")
    book.update!(title: "Middlemarch", percent: 0.4, first_read_at: 2.days.ago, last_read_at: 1.hour.ago)
    ReadingEvent.create!(user: me, reading_book: book, client_id: "1", event: "open", percent: 0.1, occurred_at: 2.days.ago)
    ReadingEvent.create!(user: me, reading_book: book, client_id: "2", event: "close", percent: 0.4, occurred_at: 1.hour.ago)
    ReadingBook.for!(me, "b").update!(title: "Persuasion", percent: 1.0, finished_at: 1.day.ago)

    sign_in me
    get reading_stats_path

    assert_response :success
    assert_select "a[href=?]", link_device_path, count: 0
    assert_select "#reading-current ~ ul li", text: /Middlemarch/
    assert_select "section[aria-labelledby=reading-finished] li", text: /Persuasion/
    assert_select "[role=img] span.bg-accent", count: 1
  end
end
