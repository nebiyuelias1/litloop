require "test_helper"

class ClubCountriesTest < ActiveSupport::TestCase
  setup do
    @club = book_clubs(:one)
    @host = users(:one)
  end

  test "groups past books by author's country, most-read first" do
    achebe = book("Things Fall Apart", "NG")
    soyinka = book("Aké", "NG")
    gebre = book("ፍቅር እስከ መቃብር", "ET")
    unknown = book("No country")

    countries = ClubCountries.new([
      read(achebe), read(achebe), read(soyinka), read(gebre), read(unknown), swap
    ])

    assert_equal %w[NG ET], countries.countries.map(&:code)
    assert_equal 2, countries.countries.first.count, "a re-read counts once"
    assert_equal [ "Aké", "Things Fall Apart" ], countries.countries.first.books.map(&:title)
    assert_equal [ "Africa" ], countries.regions
    assert_equal 1, countries.unmapped_count
    assert countries.any?
  end

  test "counts continents" do
    countries = ClubCountries.new([ read(book("A", "ET")), read(book("B", "JP")), read(book("C", "FR")) ])

    assert_equal %w[Africa Asia Europe], countries.regions.sort
  end

  test "a book by co-authors from two countries counts for both" do
    book = book("Co-written")
    book.update!(author: "Writer A and Writer B")
    book.authors.first.update!(country_code: "NG")
    book.authors.second.update!(country_code: "GH")

    countries = ClubCountries.new([ read(book.reload) ])

    assert_equal %w[GH NG], countries.countries.map(&:code).sort
    assert_equal 0, countries.unmapped_count
  end

  test "is empty without books that have a country" do
    countries = ClubCountries.new([ read(book("No country")), swap ])

    assert_not countries.any?
    assert_equal 1, countries.unmapped_count
  end

  private

  def book(title, country = nil)
    Book.create!(title: title, author: "Someone", country_of_origin: country)
  end

  def read(book)
    BookRead.new(book: book, book_club: @club, host: @host, meetup_time: 1.week.ago, meetup_location: "Cafe")
  end

  def swap
    BookRead.new(book_club: @club, host: @host, meetup_time: 1.week.ago, meetup_location: "Cafe")
  end
end
