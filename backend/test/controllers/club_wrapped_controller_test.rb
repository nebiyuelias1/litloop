require "test_helper"

class ClubWrappedControllerTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  setup do
    @club = book_clubs(:one)
    travel_to Time.zone.local(2026, 12, 10, 12)
  end

  test "shows the year as a story" do
    past_read(Time.zone.local(2026, 3, 7, 18))
    past_read(Time.zone.local(2026, 4, 4, 18))

    get book_club_wrapped_url(@club, 2026)

    assert_response :success
    assert_select "#club_wrapped[data-controller=wrapped]" do
      assert_select "section[data-wrapped-target=slide][data-kind=intro]", /#{@club.name}/
      assert_select "section[data-kind=totals]", /You met 2 times/
      assert_select "section[data-kind=summary] [data-controller=wrapped-share]"
      assert_select "section[data-wrapped-target=slide]" do |slides|
        slides.each { |slide| assert_select slide, "svg.wrapped-logo", 1 }
      end
      assert_select "[data-wrapped-target=bar]", css_select("section[data-wrapped-target=slide]").size
    end
  end

  test "shows how far back the books go" do
    { 3 => 1915, 4 => 2022 }.each do |month, year|
      past_read(Time.zone.local(2026, month, 7, 18))
      BookRead.last.update_columns(book_id: Book.create!(title: "Book #{year}", author: "Someone", page_count: 0, first_published_year: year).id)
    end

    get book_club_wrapped_url(@club, 2026)
    assert_select "section[data-kind=timeline]", /span 107 years/ do
      assert_select "[data-count-to='1915'][data-count-from='2026']", "1915"
      assert_select ".wrapped-drop", 2
    end

    get book_club_url(@club, tab: "insights")
    assert_select "#stats_timeline_section" do
      assert_select "button[aria-label='Book 1915 (1915)']"
      assert_select "li", /100 years/
    end
  end

  test "shows the year's genres" do
    { 3 => "History", 4 => "History", 5 => "Poetry" }.each do |month, genre|
      past_read(Time.zone.local(2026, month, 7, 18))
      BookRead.last.book.update!(source_categories: [ genre ])
    end

    get book_club_wrapped_url(@club, 2026)
    assert_select "section[data-kind=genres]", /Your kind of book\s+History/ do
      assert_select ".viz-genre-pie path", 2
      assert_select "li", /History\s+67%/
      assert_select "li", /Poetry\s+33%/
    end
  end

  test "shows the thickest and thinnest book, and the pace" do
    { 3 => 100, 4 => 300, 5 => 200 }.each do |month, pages|
      past_read(Time.zone.local(2026, month, 7, 18))
      BookRead.last.book.update_columns(page_count: pages, title: "The #{pages}") # fixtures aren't in the search index
    end

    get book_club_wrapped_url(@club, 2026)
    assert_select "section[data-kind=lengths]", /Thickest\s+The 300\s+300 pages\s+Thinnest\s+The 100\s+100 pages/ do
      assert_select "[data-count-to='200']", "200"
    end
    assert_select "section[data-kind=rhythm]", /A book about every 4 weeks\s+About 8 pages a day/
  end

  test "a year of meetups without books doesn't mention books" do
    [ 3, 4 ].each do |month|
      past_read(Time.zone.local(2026, month, 7, 18))
      BookRead.last.update_columns(book_id: nil)
    end

    get book_club_wrapped_url(@club, 2026)
    assert_select "section[data-kind=totals]", /You met 2 times/
    assert_select "section[data-kind=totals]", text: /book/, count: 0
    assert_select "section[data-kind=summary] dl", /2\s+meetups/
    assert_select "section[data-kind=summary] dl", text: /book/, count: 0
  end

  test "a year with fewer than two meetups has no Wrapped" do
    past_read(Time.zone.local(2026, 3, 7, 18))

    get book_club_wrapped_url(@club, 2026)

    assert_redirected_to book_club_path(@club, tab: "insights")
    assert_match(/at least two meetups/, flash[:alert])
  end

  test "a private club's Wrapped is for members" do
    @club.update!(is_private: true, application_form_url: "https://example.com/form")
    past_read(Time.zone.local(2026, 3, 7, 18))
    past_read(Time.zone.local(2026, 4, 4, 18))

    get book_club_wrapped_url(@club, 2026)
    assert_redirected_to new_user_session_path
    assert_equal book_club_wrapped_path(@club, 2026), session["user_return_to"], "signing in comes back here"

    sign_in users(:three)
    get book_club_wrapped_url(@club, 2026)
    assert_redirected_to book_club_path(@club)

    sign_in @club.owner
    get book_club_wrapped_url(@club, 2026)
    assert_response :success
  end

  test "the club page promotes the Wrapped in December, and Insights links past years" do
    past_read(Time.zone.local(2026, 3, 7, 18))
    past_read(Time.zone.local(2026, 4, 4, 18))

    get book_club_url(@club)
    assert_select "#club_wrapped_banner[href=?]", book_club_wrapped_path(@club, 2026)
    assert_select "#club_insights_wrapped_link", 0

    get book_club_url(@club, tab: "insights", period: 2026)
    assert_select "#club_insights_wrapped_link[href=?]", book_club_wrapped_path(@club, 2026)

    travel_to Time.zone.local(2027, 6, 1)
    get book_club_url(@club)
    assert_select "#club_wrapped_banner", 0
  end

  private

  def past_read(time)
    book = Book.create!(title: "Book #{time.to_i}", author: "Someone")
    read = BookRead.new(book: book, book_club: @club, host: users(:one), meetup_time: time, meetup_location: "Cafe")
    read.save!(validate: false)
  end
end
