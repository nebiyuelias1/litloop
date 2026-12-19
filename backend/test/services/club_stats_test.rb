require "test_helper"

class ClubStatsTest < ActiveSupport::TestCase
  setup do
    @club = book_clubs(:one)
    @host = users(:one)
    @now = Time.zone.local(2026, 12, 6, 12)
  end

  test "counts reading for all time and for one year" do
    a = book("A", pages: 200, language: "en")
    b = book("B", pages: 300, language: "am")
    c = book("C", language: "en")
    read(a, Time.zone.local(2025, 5, 3, 18))
    read(b, Time.zone.local(2026, 2, 7, 18))
    read(c, Time.zone.local(2026, 2, 14, 18))
    read(b, Time.zone.local(2026, 3, 7, 18))
    read(a, 1.week.from_now) # upcoming: ignored

    all = stats
    assert_equal 4, all.sessions_count
    assert_equal 3, all.books.size
    assert_equal 1, all.rereads_count
    assert_equal({ total: 500, unknown_books: 1 }, all.pages)
    assert_equal [ [ "en", 2 ], [ "am", 1 ] ], all.languages.map { [ _1.item, _1.count ] }
    assert_nil all.sessions_by_month

    year = stats(year: 2026)
    assert_equal 3, year.sessions_count
    assert_equal 2, year.sessions_by_month[2]
    assert_equal 0, year.sessions_by_month[12]
    assert_equal [ 2026, 2025 ], ClubStats.years_for(@club, now: @now)
  end

  test "the genre pie divides a book between its genres" do
    a = book("A")
    b = book("B")
    c = book("C")
    a.update!(source_categories: [ "History", "Law" ])
    b.update!(source_categories: [ "History" ])
    b.tags << Tag.create!(name: "አማርኛ")
    [ a, a, b, c ].each_with_index { |bk, i| read(bk, Time.zone.local(2026, 1, 1 + i)) }

    s = stats
    assert_equal [ [ "History", [ a, b ], 0.75 ], [ "Law", [ a ], 0.25 ] ],
      s.genre_slices.map { [ _1.genres.sole.name, _1.books.sort_by(&:id), _1.share ] }
    assert s.books_with_several_genres?
    assert_equal [ c ], s.books_without_genre
  end

  test "genres after the first five share the last slice of the pie" do
    [ "History", "History", "Law", "Poetry", "Romance", "Health", "Business", "Philosophy" ].each_with_index do |genre, i|
      bk = book("Book #{i}")
      bk.update!(source_categories: i == 7 ? [ "Business", "Philosophy" ] : [ genre ])
      read(bk, Time.zone.local(2026, 1, 1 + i))
    end

    slices = stats.genre_slices
    assert_equal %w[History Business Law Poetry Romance], slices.first(5).map { _1.genres.sole.name }
    assert_equal %w[Health Philosophy], slices.last.genres.map(&:name)
    # The last book's other genre, Business, has its own slice.
    assert_equal({ "Book 5" => [ "Health" ], "Book 7" => [ "Philosophy" ] },
      slices.last.books.to_h { |bk| [ bk.title, slices.last.genres_of(bk).map(&:name) ] })
    assert_in_delta 1.0, slices.sum(&:share)
  end

  test "there is no genre pie without genres" do
    read(book("A"), Time.zone.local(2026, 1, 1))
    assert_empty stats.genre_slices
  end

  test "new countries are the ones not read before the year" do
    read(book("Old", author: "Writer NG", country: "NG"), Time.zone.local(2025, 5, 3))
    read(book("New", author: "Writer NG", country: "NG"), Time.zone.local(2026, 5, 3))
    read(book("Newer", author: "Writer JP", country: "JP"), Time.zone.local(2026, 6, 3))

    assert_equal [ "JP" ], stats(year: 2026).new_countries.map(&:code)
    assert_nil stats.new_countries
  end

  test "author genders count each person once, unknown last" do
    a = book("A", author: "Writer W")
    a.authors.sole.update!(gender: :woman)
    b = book("B", author: "Writer W")
    c = book("C", author: "Writer M and Writer U")
    c.authors.first.update!(gender: :man)
    [ a, b, c ].each_with_index { |bk, i| read(bk, Time.zone.local(2026, 1, 1 + i)) }

    s = stats
    assert_equal({ "woman" => 1, "man" => 1, "unknown" => 1 }, s.author_genders)
    assert_equal [ "Writer W", 2 ], [ s.most_read_author.item.name, s.most_read_author.count ]
  end

  test "poll stats and near misses" do
    session = book_reads(:one)
    session.update_columns(meetup_time: Time.zone.local(2026, 3, 1))
    polls(:one).draw!

    s = stats
    assert_equal({ count: 1, votes: 2, ties: 1, draws: 1 }, s.polls)
    assert_equal 1, s.near_misses.size
  end

  test "people stats need permission to see the members" do
    session = read(book("A"), Time.zone.local(2026, 3, 1))
    BookReadRsvp.create!(book_read: session, user: users(:two), status: :going)
    session.discussion_questions.create!(content: "Why?", user: users(:two), status: :revealed)

    visible = stats(viewer: @host)
    assert_equal [ users(:two) ], visible.top_rsvpers.map(&:item)
    assert_equal [ users(:two) ], visible.top_question_askers.map(&:item)
    assert_equal 1.0, visible.average_going

    @club.update!(is_private: true, application_form_url: "https://example.com/form")
    hidden = stats(viewer: users(:three))
    assert_empty hidden.top_rsvpers
    assert_empty hidden.top_question_askers
    assert_equal 1.0, hidden.average_going, "aggregates stay"
  end

  test "a private club's polls and meetup places are only for its members" do
    book_reads(:one).update_columns(meetup_time: Time.zone.local(2026, 3, 1))
    polls(:one).draw!
    2.times { |i| read(book("B#{i}"), Time.zone.local(2026, 4, 1 + i), "12 Secret Street") }
    @club.update!(is_private: true, application_form_url: "https://example.com/form")

    [ nil, users(:three) ].each do |outsider|
      hidden = stats(viewer: outsider)
      assert_nil hidden.polls
      assert_empty hidden.near_misses
      assert_nil hidden.favorite_location
    end
    assert_equal 1, stats.polls[:count]
    assert_equal "12 Secret Street", stats.favorite_location.item
  end

  test "questions that aren't revealed yet don't count" do
    session = read(book("A"), Time.zone.local(2026, 3, 1))
    session.discussion_questions.create!(content: "Draft?", user: users(:two))
    session.discussion_questions.create!(content: "Approved?", user: users(:two), status: :approved)

    assert_empty stats.top_question_askers
    assert_equal 0, stats.questions_count
  end

  test "a tie has no favorite day, place or author" do
    read(book("A", author: "Writer A"), Time.zone.local(2026, 3, 7, 18), "Tomoca") # Saturday
    read(book("B", author: "Writer B"), Time.zone.local(2026, 3, 10, 18), "Kaldi's") # Tuesday
    assert_nil stats.favorite_weekday

    read(book("C", author: "Writer A"), Time.zone.local(2026, 3, 14, 18), "Tomoca")
    read(book("D", author: "Writer B"), Time.zone.local(2026, 3, 17, 18), "Kaldi's")
    assert_nil stats.favorite_weekday
    assert_nil stats.favorite_location
    assert_nil stats.most_read_author
  end

  test "0 pages means unknown, and language names join their code" do
    read(book("A", pages: 0, language: "English"), Time.zone.local(2026, 3, 1))
    assert_nil stats.pages

    read(book("B", pages: 120, language: "en"), Time.zone.local(2026, 3, 2))
    read(book("C", language: "Multiple languages"), Time.zone.local(2026, 3, 3))
    assert_equal({ total: 120, unknown_books: 2 }, stats.pages)
    assert_equal [ [ "en", 2 ], [ "Multiple languages", 1 ] ], stats.languages.map { [ _1.item, _1.count ] }
  end

  test "rhythm and most loved book" do
    a = book("A")
    read(a, Time.zone.local(2026, 3, 7, 18), "Tomoca")
    read(book("B"), Time.zone.local(2026, 3, 14, 18), "  Tomoca ")
    Rating.create!(user: users(:one), book: a, score: 5)
    Rating.create!(user: users(:two), book: a, score: 4)
    BookClubMember.find_or_create_by!(user: users(:two), book_club: @club)

    s = stats
    assert_equal 6, s.favorite_weekday # Saturday
    assert_equal [ "Tomoca", 2 ], [ s.favorite_location.item, s.favorite_location.count ]
    assert_equal({ book: a, score: 4.5 }, s.most_loved_book)
  end

  test "the thickest, thinnest and average book, leaving out unknown page counts" do
    thin, thick = book("Thin", pages: 53), book("Thick", pages: 745)
    read(thin, Time.zone.local(2026, 1, 1))
    read(book("Unknown", pages: 0), Time.zone.local(2026, 1, 2))
    assert_nil stats.book_lengths, "one book has nothing to compare with"

    read(thick, Time.zone.local(2026, 1, 3))
    read(thick, Time.zone.local(2026, 1, 4)) # a second session doesn't weigh double
    assert_equal({ thickest: thick, thinnest: thin, average: 399 }, stats.book_lengths)
  end

  test "the usual gap is the median between meetups about a book" do
    [ 1, 29 ].each { |day| read(book("Jan #{day}"), Time.zone.local(2026, 1, day, 18)) }
    assert_nil stats.usual_gap

    read(book("Feb"), Time.zone.local(2026, 2, 26, 18))
    read(nil, Time.zone.local(2026, 2, 27, 18)) # a book swap
    read(book("After a break"), Time.zone.local(2026, 7, 1, 18))
    assert_equal 28, stats.usual_gap
  end

  test "pages a day skips unknown books and counts a book in two sessions once" do
    read(book("First", pages: 900), Time.zone.local(2026, 1, 1)) # no telling when they began it
    long = book("Long", pages: 300)
    read(long, Time.zone.local(2026, 1, 11))
    assert_nil stats.pages_per_day, "one book isn't a pace"

    read(long, Time.zone.local(2026, 1, 21))
    read(book("Unknown"), Time.zone.local(2026, 3, 1))
    read(book("Last", pages: 100), Time.zone.local(2026, 3, 21))
    assert_equal 10, stats.pages_per_day # 400 pages in 40 days
  end

  private

  def stats(year: nil, viewer: @host)
    ClubStats.new(@club, year: year, viewer: viewer, now: @now)
  end

  def book(title, author: "Someone #{title}", pages: nil, language: nil, country: nil)
    b = Book.create!(title: title, author: author, page_count: pages, language: language)
    b.authors.each { |a| a.update!(country_code: country) } if country
    b
  end

  def read(book, time, location = "Cafe")
    r = BookRead.new(book: book, book_club: @club, host: @host, meetup_time: time, meetup_location: location)
    r.save!(validate: false)
    r
  end
end
