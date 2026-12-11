require "test_helper"

class Books::IsbnRepairTest < ActiveSupport::TestCase
  setup do
    Book.rebuild_search_index
  end

  def row(title:, source: "Mereb", isbn: nil, publisher: nil)
    { "title" => title, "source" => source, "isbn" => isbn, "publisher" => publisher }
  end

  test "replaces a publisher stored as the isbn with the row's isbn" do
    book = Book.create!(title: "ኦሮማይ", author: "በዓሉ ግርማ", source: "Mereb", publisher: "Kuraz", isbn: "Kuraz")

    result = Books::IsbnRepair.new([ row(title: "ኦሮማይ", isbn: "9789994400010", publisher: "Kuraz") ]).call

    assert_equal "9789994400010", book.reload.isbn
    assert_equal 1, result.fixed
  end

  test "clears a publisher stored as the isbn when the row has no isbn" do
    book = Book.create!(title: "ኦሮማይ", author: "በዓሉ ግርማ", source: "Mereb", isbn: "Pearson UK")

    result = Books::IsbnRepair.new([ row(title: "ኦሮማይ", publisher: "Pearson UK") ]).call

    assert_nil book.reload.isbn
    assert_equal 1, result.cleared
  end

  test "fills a blank isbn" do
    book = Book.create!(title: "ኦሮማይ", author: "በዓሉ ግርማ", source: "Mereb")

    Books::IsbnRepair.new([ row(title: "ኦሮማይ", isbn: "9789994400010") ]).call

    assert_equal "9789994400010", book.reload.isbn
  end

  test "leaves an isbn that wasn't written by the bug alone" do
    book = Book.create!(title: "ኦሮማይ", author: "በዓሉ ግርማ", source: "Mereb", isbn: "9780000000001")

    result = Books::IsbnRepair.new([ row(title: "ኦሮማይ", isbn: "9789994400010", publisher: "Kuraz") ]).call

    assert_equal "9780000000001", book.reload.isbn
    assert_equal 1, result.untouched
  end

  test "ignores a book with the same title from another source" do
    book = Book.create!(title: "ኦሮማይ", author: "በዓሉ ግርማ", source: "Goodreads", isbn: "Kuraz")

    Books::IsbnRepair.new([ row(title: "ኦሮማይ", isbn: "9789994400010", publisher: "Kuraz") ]).call

    assert_equal "Kuraz", book.reload.isbn
  end

  test "dry run counts without writing" do
    book = Book.create!(title: "ኦሮማይ", author: "በዓሉ ግርማ", source: "Mereb", isbn: "Kuraz")

    result = Books::IsbnRepair.new([ row(title: "ኦሮማይ", isbn: "9789994400010", publisher: "Kuraz") ], dry_run: true).call

    assert_equal "Kuraz", book.reload.isbn
    assert_equal 1, result.fixed
  end
end
