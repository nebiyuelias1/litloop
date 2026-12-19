require "test_helper"

class BookLookup::MergerTest < ActiveSupport::TestCase
  def result(source, **attrs)
    BookLookup::Result.new(source:, source_url: "https://#{source}.example/#{attrs[:title].parameterize}", **attrs)
  end

  test "editions and providers of the same work become one result with the best fields" do
    google = [
      result("google_books", title: "Oromay", author: "Baalu Girma", description: "Short blurb.",
             cover_image: "https://google/cover.jpg", isbn: "9780306406157", published_at: Date.new(2008, 3, 4), page_count: 300),
      result("google_books", title: "Oromay", author: "Baalu Girma", isbn: "9781861972712", published_at: Date.new(1983, 1, 1), page_count: 310)
    ]
    open_library = [
      result("open_library", title: "Oromay: A Novel", author: "Baalu Girma", isbn: "Not an ISBN",
             description: "A much longer description of the novel and its history.", published_at: Date.new(1983, 1, 1), page_count: 900)
    ]

    merged = BookLookup::Merger.new([ google, open_library ]).call

    assert_equal 1, merged.size
    book = merged.first
    assert_equal "Oromay", book.title # the top-ranked result's title
    assert_equal "A much longer description of the novel and its history.", book.description
    assert_equal "https://google/cover.jpg", book.cover_image
    assert_equal "9780306406157", book.isbn
    assert_equal Date.new(1983, 1, 1), book.published_at # first publication
    assert_equal 310, book.page_count # median
    assert_equal %w[google_books open_library], book.sources.map { |s| s[:source] } # one entry per distinct link
  end

  test "different books and different volumes stay separate" do
    google = [
      result("google_books", title: "ፍቅር እስከ መቃብር ክፍል አንድ", author: "ሐዲስ ዓለማየሁ"),
      result("google_books", title: "ፍቅር እስከ መቃብር ክፍል ሁለት", author: "ሐዲስ ዓለማየሁ"),
      result("google_books", title: "ኦሮማይ", author: "በዓሉ ግርማ")
    ]
    assert_equal 3, BookLookup::Merger.new([ google, [] ]).call.size
  end

  test "books several providers agree on rank above single-provider ones" do
    google = [ result("google_books", title: "Only Google", author: "A"), result("google_books", title: "Dune", author: "Frank Herbert") ]
    open_library = [ result("open_library", title: "Dune", author: "Frank Herbert") ]

    titles = BookLookup::Merger.new([ google, open_library ]).call.map(&:title)
    assert_equal [ "Dune", "Only Google" ], titles
  end

  test "Open Library and Google language codes compare equal after mapping" do
    google = [ result("google_books", title: "Dune", author: "Frank Herbert", language: "en") ]
    open_library = [ result("open_library", title: "Dune", author: "Frank Herbert", language: "en") ]
    assert_equal 1, BookLookup::Merger.new([ google, open_library ]).call.size
  end

  test "keeps every category from every provider, once each" do
    google = [ result("google_books", title: "Dune", author: "Frank Herbert", categories: [ "Fiction" ]) ]
    open_library = [ result("open_library", title: "Dune", author: "Frank Herbert", categories: [ "Fiction", *"A".."H", "Science fiction" ]) ]

    assert_equal [ "Fiction", *"A".."H", "Science fiction" ], BookLookup::Merger.new([ google, open_library ]).call.sole.categories
  end
end
