require "test_helper"

class ClubInsightsControllerTest < ActionDispatch::IntegrationTest
  setup do
    @club = book_clubs(:one)
  end

  test "the club page has an Insights tab that shades countries read in past sessions" do
    past_read(Book.create!(title: "Things Fall Apart", author: "Chinua Achebe", country_of_origin: "NG"))
    past_read(Book.create!(title: "No country", author: "Someone"))

    get book_club_url(@club)

    assert_response :success
    assert_select "[role=tab][data-tab=insights]", /Insights/
    assert_select "section[data-tab=insights]" do
      assert_select "svg.countries-map path[data-code=NG]", 1
      assert_select "button[data-code=NG]", /Nigeria/
      assert_select "[data-countries-map-target=detail][data-code=NG] a", /Things Fall Apart/
      assert_select "#club_insights_unmapped", /1 book/
    end
  end

  test "Insights shows the genres read, in the reader's language" do
    past_read(Book.create!(title: "History book", author: "Someone", source_categories: [ "History" ]))
    past_read(Book.create!(title: "No genre", author: "Someone"))

    get book_club_url(@club)
    assert_select "#stats_genres .viz-genre-pie path", 1
    assert_select "#stats_genres li", /History\s+1 book\s+100%/
    assert_select "#stats_genres details", 2
    assert_select "#stats_genres details:first-child a[href='#{book_path(Book.find_by!(title: "History book"))}']", /History book/
    assert_select "#stats_genres_unknown summary", /1 book has no genre yet/
    assert_select "#stats_genres_unknown a", /No genre/
  end

  test "Insights compares the books' page counts and shows the pace" do
    [ 100, 300, 200 ].each_with_index do |pages, i|
      past_read(Book.create!(title: "#{pages} pages long", author: "Someone", page_count: pages))
      BookRead.where(book_club: @club).order(:id).last.update_columns(meetup_time: (71 - i * 28).days.ago)
    end

    get book_club_url(@club)
    assert_select "#stats_lengths li", 3
    assert_select "#stats_lengths li", /Thickest\s+300 pages long\s+300 pages/
    assert_select "#stats_lengths li", /Average\s+200 pages/
    assert_select "#stats_rhythm_section", /Discusses a book about every 4 weeks/
    assert_select "#stats_rhythm_section", /about 9 pages a day/
  end

  test "upcoming reads don't count as explored" do
    book = Book.create!(title: "Aké", author: "Wole Soyinka", country_of_origin: "NG")
    BookRead.create!(book: book, book_club: @club, host: users(:one), meetup_time: 1.week.from_now, meetup_location: "Cafe")

    get book_club_url(@club)

    assert_select "svg.countries-map path[data-code]", 0
    assert_select "#club_insights_no_books", /No books read so far/
    assert_select "nav a[data-turbo-frame=club_insights_body]", 0, "no past meetups, no years to pick"
  end

  test "read books without a country don't say nothing was read" do
    past_read(Book.create!(title: "Unknown origins", author: "Someone"))

    get book_club_url(@club)

    assert_select "#club_insights_no_books", 0
    assert_select "section[data-tab=insights]", /No countries yet/
    assert_select "#club_insights_unmapped", /1 book/
  end

  test "tiny countries get a dot marker" do
    past_read(Book.create!(title: "Singapore book", author: "Someone", country_of_origin: "SG"))

    get book_club_url(@club)

    assert_select "g[data-countries-map-target=marker][data-code=SG] circle.countries-map-dot"
  end

  test "?tab=insights opens the Insights tab" do
    get book_club_url(@club, tab: "insights")
    assert_select "[data-controller=club-tabs][data-club-tabs-active-value=insights]"

    get book_club_url(@club, tab: "bogus")
    assert_select "[data-club-tabs-active-value]", 0
  end

  test "the book page shows the author's country only when it's set" do
    book = Book.create!(title: "Things Fall Apart", author: "Chinua Achebe", country_of_origin: "NG")
    get book_url(book)
    assert_select "dl dt", text: "Author's country"
    assert_select "dl dd [data-region-name-code-value=NG]", "Nigeria"

    book.update!(country_of_origin: nil)
    get book_url(book)
    assert_select "dl dt", text: "Author's country", count: 0
  end

  test "insights show reading stats and switch period inside the frame" do
    past_read(Book.create!(title: "Things Fall Apart", author: "Chinua Achebe", page_count: 209))

    get book_club_url(@club, tab: "insights")
    assert_select "turbo-frame#club_insights_body #club_stats", /209/
    assert_select "nav a[data-turbo-frame=club_insights_body]", 2, "All time and the club's only year"

    get book_club_url(@club, tab: "insights", period: Time.current.year)
    assert_select "nav a[data-turbo-frame=club_insights_body]", minimum: 2
    assert_select "#club_stats", /Meetups by month/

    get book_club_url(@club, tab: "insights", period: 1999)
    assert_select "#club_stats", text: /Meetups by month/, count: 0
  end

  test "a year's new countries show as names, not markup" do
    past_read(Book.create!(title: "Kokoro", author: "Natsume Soseki", country_of_origin: "JP"))

    get book_club_url(@club, tab: "insights", period: 1.week.ago.year)

    assert_select "#club_insights_new_countries [data-region-name-code-value=JP]", "Japan"
    assert_select "#club_insights_new_countries", text: /<span/, count: 0
  end

  test "a year of sessions without books names the year" do
    past_read(nil)

    get book_club_url(@club, tab: "insights", period: 1.week.ago.year)

    assert_select "#club_insights_no_books", /No books read in #{1.week.ago.year}/
    assert_select "#club_insights_no_books", text: /so far|first meetup/, count: 0
  end

  test "a malformed period shows all time" do
    past_read(Book.create!(title: "Kokoro", author: "Natsume Soseki"))

    [ "period[]=2026", "period[a]=2026", "period=abc" ].each do |query|
      get "#{book_club_path(@club)}?tab=insights&#{query}"
      assert_response :success
      assert_select "#stats_months", 0
    end
  end

  test "in the apps, switching the period doesn't propose a new screen" do
    past_read(Book.create!(title: "Kokoro", author: "Natsume Soseki"))
    url = book_club_url(@club, tab: "insights", period: 1.week.ago.year)

    get url
    assert_select "nav a[data-turbo-frame=club_insights_body][data-turbo-action=advance]", minimum: 2
    get url, headers: { "User-Agent" => "Hotwire Native Android; bridge-components: [session tab-bar]" }
    assert_select "nav a[data-turbo-frame=club_insights_body]", minimum: 2
    assert_select "nav a[data-turbo-action]", 0
  end

  test "near misses link to their books in a new tab" do
    book_reads(:one).update_columns(meetup_time: 1.week.ago)
    polls(:one).draw!
    titles = [ books(:one), books(:two) ].map(&:title)

    get book_club_url(@club, tab: "insights")
    assert_select "#stats_polls_section li a[target=_blank]", 2 do |links|
      assert_equal titles.sort, links.map(&:text).sort
      assert_equal [ book_path(books(:one)), book_path(books(:two)) ].sort, links.map { |link| link["href"] }.sort
    end

    get book_club_url(@club, tab: "insights"), headers: { "User-Agent" => "Hotwire Native Android; bridge-components: [session tab-bar]" }
    assert_select "#stats_polls_section li a", 2
    assert_select "#stats_polls_section li a[target]", 0
  end

  test "a near miss without a book shows its name as plain text" do
    book_reads(:one).update_columns(meetup_time: 1.week.ago)
    poll_options(:one).update!(book: nil, content: "<b>Any</b> novella")
    polls(:one).draw!

    get book_club_url(@club, tab: "insights")
    assert_select "#stats_polls_section li a", 1
    assert_select "#stats_polls_section li b", 0
    assert_select "#stats_polls_section li", /<b>Any<\/b> novella/
  end

  private

  def past_read(book)
    read = BookRead.new(book: book, book_club: @club, host: users(:one), meetup_time: 1.week.ago, meetup_location: "Cafe")
    read.save!(validate: false)
  end
end
