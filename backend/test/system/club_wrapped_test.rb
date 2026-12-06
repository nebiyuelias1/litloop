require "application_system_test_case"

class ClubWrappedSystemTest < ApplicationSystemTestCase
  setup do
    @club = book_clubs(:one)
    [ Time.zone.local(2026, 3, 7, 18), Time.zone.local(2026, 4, 4, 18) ].each do |time|
      book = Book.create!(title: "Book #{time.month}", author: "Someone", page_count: 100)
      BookRead.new(book: book, book_club: @club, host: users(:one), meetup_time: time, meetup_location: "Cafe").save!(validate: false)
    end
  end

  test "stepping through the story with taps and keys" do
    visit book_club_wrapped_path(@club, 2026)

    assert_selector "section[data-kind=intro]", text: @club.name
    find("button[aria-label=Next]").click
    assert_selector "section[data-kind=totals]", text: "You met 2 times"
    assert_no_selector "section[data-kind=intro]"

    find("body").send_keys(:arrow_right)
    find("body").send_keys(:arrow_right)
    assert_selector "section[data-kind=summary]", text: "200"
    assert_button "Save image"

    # The last slide stays put; back goes back.
    find("button[aria-label=Next]").click
    assert_selector "section[data-kind=summary]"
    find("button[aria-label=Previous]").click
    assert_selector "section[data-kind=rhythm]"

    # Sound can be muted, and the choice is remembered.
    find("button[aria-label=Sound][aria-pressed=true]").click
    assert_selector "button[aria-label=Sound][aria-pressed=false]"
    visit book_club_wrapped_path(@club, 2026)
    assert_selector "button[aria-label=Sound][aria-pressed=false]"
    find("button[aria-label=Sound]").click
    assert_selector "button[aria-label=Sound][aria-pressed=true]"

    find("body").send_keys(:escape)
    assert_current_path book_club_path(@club, tab: "insights")
  end
end
