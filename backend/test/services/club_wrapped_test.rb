require "test_helper"

class ClubWrappedTest < ActiveSupport::TestCase
  setup do
    @club = book_clubs(:one)
    @host = users(:one)
    @now = Time.zone.local(2026, 12, 10, 12)
  end

  test "a quiet year only gets the slides it has data for" do
    a = book("A", pages: 120)
    b = book("B")
    read(a, Time.zone.local(2026, 3, 7, 18))
    read(b, Time.zone.local(2026, 4, 4, 18))

    wrapped = wrapped(2026)
    assert wrapped.available?
    assert_equal %i[intro totals rhythm summary], wrapped.slides.map(&:kind)
    assert_equal({ sessions: 2, books: 2, pages: 120, shelf: [ a, b ] }, wrapped.slides.second.data)
    assert_equal [ [ 2, :meetups ], [ 2, :books ], [ 120, :pages ] ], wrapped.summary
  end

  test "a full year tells the whole story" do
    a = book("A", author: "Writer W", country: "NG")
    a.authors.sole.update!(gender: :woman)
    session = read(a, Time.zone.local(2026, 3, 7, 18))
    read(book("B", country: "JP"), Time.zone.local(2026, 4, 4, 18))
    BookReadRsvp.create!(book_read: session, user: users(:two), status: :going)
    Rating.create!(user: users(:one), book: a, score: 5)
    Rating.create!(user: users(:two), book: a, score: 4)
    BookClubMember.find_or_create_by!(user: users(:two), book_club: @club)
    book_reads(:one).update_columns(meetup_time: Time.zone.local(2026, 5, 2, 18))
    polls(:one).draw!

    slides = wrapped(2026).slides.index_by(&:kind)
    assert_equal %i[intro totals countries authors loved polls near_miss busiest people rhythm summary], slides.keys
    assert_equal %w[NG JP].sort, slides[:countries].data[:countries].map(&:code).sort
    assert_equal %w[NG JP], slides[:countries].data[:route], "in reading order"
    assert_equal :draw, slides[:polls].data[:draw].settled_by
    assert_equal users(:two), slides[:people].data[:rsvpers].first.item
  end

  test "the timeline slide needs two books with different first-published years" do
    a, b = book("A"), book("B")
    a.update!(first_published_year: 1915)
    read(a, Time.zone.local(2026, 3, 7, 18))
    read(b, Time.zone.local(2026, 4, 4, 18))
    assert_not_includes wrapped(2026).slides.map(&:kind), :timeline

    b.update!(first_published_year: 2022)
    slide = wrapped(2026).slides.find { |s| s.kind == :timeline }
    assert_equal 107, slide.data.span
  end

  test "the genres slide needs two books, and half the year's, with a genre" do
    a, b, c, d, e = %w[A B C D E].map { |title| book(title) }
    [ a, b, c, d, e ].each_with_index { |bk, i| read(bk, Time.zone.local(2026, 3, 7 + i, 18)) }
    a.update!(source_categories: [ "History" ])
    b.update!(source_categories: [ "Poetry" ])
    assert_nil genres_slide, "only 2 of 5 books"

    c.update!(source_categories: [ "Law" ])
    assert_nil genres_slide.data[:top], "no genre leads"
    assert_equal 2, genres_slide.data[:unknown]

    d.update!(source_categories: [ "Law" ])
    assert_equal "Law", genres_slide.data[:top].genres.sole.name
  end

  test "member slides are left out for people outside a private club" do
    session = read(book("A"), Time.zone.local(2026, 3, 7, 18))
    read(book("B"), Time.zone.local(2026, 4, 4, 18))
    BookReadRsvp.create!(book_read: session, user: users(:two), status: :going)

    assert_includes wrapped(2026).slides.map(&:kind), :people

    @club.update!(is_private: true, application_form_url: "https://example.com/form")
    assert_not_includes wrapped(2026, viewer: users(:three)).slides.map(&:kind), :people
  end

  test "needs two past meetups in the year" do
    read(book("A"), Time.zone.local(2025, 3, 7, 18))
    read(book("B"), Time.zone.local(2026, 3, 7, 18))
    read(book("C"), Time.zone.local(2026, 12, 20, 18)) # upcoming

    assert_not wrapped(2026).available?
    assert_not ClubWrapped.available?(@club, 2026, now: @now)

    read(book("D"), Time.zone.local(2026, 12, 1, 18))
    assert wrapped(2026).available?
    assert ClubWrapped.available?(@club, 2026, now: @now)
  end

  test "the season is December and January" do
    assert_equal 2026, ClubWrapped.season_year(Time.zone.local(2026, 12, 1))
    assert_equal 2026, ClubWrapped.season_year(Time.zone.local(2027, 1, 31))
    assert_nil ClubWrapped.season_year(Time.zone.local(2027, 2, 1))
    assert_nil ClubWrapped.season_year(Time.zone.local(2026, 11, 30))
  end

  private

  def genres_slide
    wrapped(2026).slides.find { |slide| slide.kind == :genres }
  end

  def wrapped(year, viewer: @host)
    ClubWrapped.new(@club, year, viewer: viewer, now: @now)
  end

  def book(title, author: "Someone #{title}", pages: nil, country: nil)
    b = Book.create!(title: title, author: author, page_count: pages)
    b.authors.each { |a| a.update!(country_code: country) } if country
    b
  end

  def read(book, time, location = "Cafe")
    r = BookRead.new(book: book, book_club: @club, host: @host, meetup_time: time, meetup_location: location)
    r.save!(validate: false)
    r
  end
end
