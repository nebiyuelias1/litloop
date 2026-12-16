require "test_helper"
require "rake"

class AuthorsRakeTest < ActiveSupport::TestCase
  setup do
    Rails.application.load_tasks if Rake::Task.tasks.empty?
    Rake::Task.tasks.each(&:reenable)
  end

  test "backfill links unlinked books and copies legacy countries" do
    book = Book.create!(title: "Legacy", author: "Old Writer", country_of_origin: "KE")
    BookAuthor.where(book: book).delete_all

    capture_io { Rake::Task["authors:backfill"].invoke }

    assert_equal "KE", book.reload.authors.sole.country_code
  end

  test "import sets gender and country by code or name, skipping bad rows" do
    a = Author.create!(name: "Writer A")
    b = Author.create!(name: "Writer B")
    file = Tempfile.new([ "authors", ".csv" ])
    file.write("author_id,gender,country\n#{a.id},woman,Ethiopia\n#{b.id},robot,KE\n")
    file.close

    _, err = capture_io { Rake::Task["authors:import"].invoke(file.path) }

    assert a.reload.gender_woman?
    assert_equal "ET", a.country_code
    assert b.reload.gender_unknown?
    assert_match(/unknown gender "robot"/, err)
  end

  test "missing lists authors of club-read books lacking facts" do
    book = Book.create!(title: "Read", author: "Needs Facts")
    BookRead.new(book: book, book_club: book_clubs(:one), host: users(:one), meetup_time: 1.week.ago, meetup_location: "Cafe").save!(validate: false)

    out, = capture_io { Rake::Task["authors:missing"].invoke }

    assert_match(/Needs Facts/, out)
  end

  test "backfill doesn't guess which co-author a book's country belongs to" do
    book = Book.create!(title: "Co-written", author: "Writer A and Writer B", country_of_origin: "NG")

    _, err = capture_io { Rake::Task["authors:backfill"].invoke }

    assert_equal [ nil, nil ], book.reload.authors.map(&:country_code)
    assert_equal [ "NG" ], book.country_codes
    assert_match(/Co-written.*Writer A.*Writer B/, err)
  end
end
