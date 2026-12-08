require "test_helper"

class Books::CatalogueMatchTest < ActiveSupport::TestCase
  setup do
    Book.rebuild_search_index
    @oromay = Book.create!(title: "ኦሮማይ", author: "በዓሉ ግርማ", isbn: "0-306-40615-2")
  end

  test "finds the catalogue book by a valid ISBN in another format" do
    assert_equal @oromay, Books::CatalogueMatch.find(Book.new(title: "Oromay", author: "Baalu Girma", isbn: "978-0306406157"))
  end

  test "finds the catalogue book by a near-identical title and author" do
    assert_equal @oromay, Books::CatalogueMatch.find(Book.new(title: "ኦሮማይ።", author: "በአሉ ግርማ"))
  end

  test "different editions of the same work still match" do
    @oromay.update!(page_count: 200)
    assert_equal @oromay, Books::CatalogueMatch.find(Book.new(title: "ኦሮማይ", author: "በዓሉ ግርማ", isbn: "9781861972712", page_count: 400))
  end

  test "a different book by the same author doesn't match" do
    assert_nil Books::CatalogueMatch.find(Book.new(title: "ከአድማስ ባሻገር", author: "በዓሉ ግርማ"))
  end

  test "an unknown author is never enough on its own" do
    assert_nil Books::CatalogueMatch.find(Book.new(title: "ኦሮማይ", author: Book::UNKNOWN_AUTHOR))
  end

  test "FTS syntax in a title doesn't raise" do
    assert_nil Books::CatalogueMatch.find(Book.new(title: 'He said "NEAR(" AND', author: "Someone"))
  end

  test "a provider result tagged with another language still matches" do
    # Catalogue books default to "am"; Google often reports "en" for the same work.
    fikir = Book.create!(title: "Fikir Eske Mekabir", author: "Haddis Alemayehu")
    assert_equal fikir, Books::CatalogueMatch.find(Book.new(title: "Fikir Eske Mekabir", author: "Haddis Alemayehu", language: "en"))
  end

  test "finds a book stored with a hyphenated ISBN" do
    stored = Book.create!(title: "ፍቅር እስከ መቃብር", author: "ሐዲስ ዓለማየሁ", isbn: "978-1-86197-271-2")
    assert_equal stored, Books::CatalogueMatch.find(Book.new(title: "Fikir Eske Mekabir", author: "Haddis Alemayehu", isbn: "9781861972712"))
  end

  test "the ISBN match isn't lost among many books sharing its digits" do
    60.times { |i| Book.create!(title: "Filler #{i}", author: "Someone", isbn: "x7271#{i}") }
    stored = Book.create!(title: "ፍቅር እስከ መቃብር", author: "ሐዲስ ዓለማየሁ", isbn: "9781861972712")
    assert_equal stored, Books::CatalogueMatch.find(Book.new(title: "Fikir Eske Mekabir", author: "Haddis Alemayehu", isbn: "978-1861972712"))
  end

  test "finds a title with its words in another order" do
    stored = Book.create!(title: "Red Blue", author: "Someone Else")
    assert_equal stored, Books::CatalogueMatch.find(Book.new(title: "Blue Red", author: "Someone Else"))
  end
end
