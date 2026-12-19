require "test_helper"

class ClubGenreReportTest < ActiveSupport::TestCase
  setup do
    Book.rebuild_search_index
    BookRead.destroy_all
    @one, @two = book_clubs(:one), book_clubs(:two)
    @history = book("History book", "History", "Law")
    @poetry = book("Poems", "Poetry")
    @unknown = book("No genre")
  end

  def book(title, *categories) = Book.create!(title: title, author: "Someone", source_categories: categories)

  def read(club, book, at = 1.week.ago)
    BookRead.new(book: book, book_club: club, host: users(:one), meetup_time: at, meetup_location: "Cafe").save!(validate: false)
  end

  test "counts a book once per club, past sessions only" do
    2.times { read(@one, @history) }
    read(@two, @history)
    read(@two, @unknown)
    read(@one, @poetry, 1.week.from_now)
    @history.tags << Tag.create!(name: "አማርኛ")

    report = ClubGenreReport.new
    assert_equal({ "History" => 2, "Law" => 2 }, report.genres)
    assert_equal [ 3, 2 ], [ report.reads_count, report.with_genre_count ]
    assert_equal [ [ @two, 2, 1 ], [ @one, 1, 0 ] ], report.clubs.map { [ _1.club, _1.books_count, _1.without_genre_count ] }
    assert_equal [ @unknown ], report.books_without_genre
  end

  test "doesn't ask for a genre again once an admin removed a book's only one" do
    read(@one, @poetry)
    read(@one, @unknown)
    @poetry.tags.destroy(@poetry.tags.sole)

    report = ClubGenreReport.new
    assert_equal [ @unknown ], report.books_without_genre
    assert_equal 2, report.clubs.sole.without_genre_count, "still counted as having none"
  end

  test "is empty when nothing was read" do
    report = ClubGenreReport.new
    assert_empty report.genres
    assert_empty report.clubs
    assert_equal 0, report.reads_count
  end
end
