require "test_helper"
require "rake"

class BooksRakeTest < ActiveSupport::TestCase
  setup do
    Rails.application.load_tasks if Rake::Task.tasks.empty?
    Rake::Task.tasks.each(&:reenable)
    @book = Book.create!(title: "The Trial: A Novel (English Edition)", author: "Franz Kafka", published_at: Date.new(2014, 1, 20))
    BookRead.new(book: @book, book_club: book_clubs(:one), host: users(:one), meetup_time: 1.week.ago, meetup_location: "Cafe").save!(validate: false)
  end

  test "missing_years lists club-read books with a suggestion, and changes nothing" do
    Book.create!(title: "Never read", author: "Someone")
    match = BookLookup::Result.new(title: "Der Prozess", published_at: Date.new(1925), source_url: "https://openlibrary.org/works/X")

    out, err = missing_years([ match ])

    row = CSV.parse(out, headers: true).find { |r| r["book_id"] == @book.id.to_s }
    assert_equal [ "1925", "Der Prozess", "2014-01-20" ], row.values_at("first_published_year", "matched_title", "edition_date")
    assert_includes @searched, { title: "The Trial A Novel", author: "Franz Kafka", max_candidates: 1 }
    assert_no_match(/Never read/, out)
    assert_no_match(/didn't answer/, err)
    assert_nil @book.reload.first_published_year
  end

  test "missing_years still lists books when Open Library is down" do
    out, err = missing_years(nil)

    assert_match(/The Trial/, out)
    assert_match(/Open Library didn't answer/, err)
  end

  test "import_years sets checked years, skipping blanks and bad rows" do
    other = Book.create!(title: "Other", author: "Someone", first_published_year: 1950)
    bad = Book.create!(title: "Bad", author: "Someone")
    file = Tempfile.new([ "years", ".csv" ])
    file.write("book_id,first_published_year\n#{@book.id},1925\n#{other.id},\n#{bad.id},19th century\n0,1900\n")
    file.close

    out, err = capture_io { Rake::Task["books:import_years"].invoke(file.path) }

    assert_match(/Updated 1 books/, out)
    assert_equal 1925, @book.reload.first_published_year
    assert_equal 1950, other.reload.first_published_year
    assert_nil bad.reload.first_published_year
    assert_match(/Bad: .*not a number/, err)
    assert_match(/no such book/, err)
  end

  test "import_years reads a CSV that Excel saved as UTF-8" do
    file = Tempfile.new([ "years", ".csv" ])
    file.write("\uFEFFbook_id,title,first_published_year\r\n#{@book.id},ፍቅር እስከ መቃብር,1925\r\n")
    file.close

    capture_io { Rake::Task["books:import_years"].invoke(file.path) }
    assert_equal 1925, @book.reload.first_published_year
  end

  private

  def missing_years(results)
    @searched = []
    provider = Object.new
    provider.define_singleton_method(:search) { results }
    build = ->(**args) { @searched << args; provider }
    BookLookup::Providers::OpenLibrary.stub(:new, build) do
      capture_io { Rake::Task["books:missing_years"].invoke }
    end
  end
end
