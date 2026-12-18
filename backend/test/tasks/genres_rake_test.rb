require "test_helper"
require "rake"

class GenresRakeTest < ActiveSupport::TestCase
  include ActiveJob::TestHelper

  setup do
    Rails.application.load_tasks unless Rake::Task.task_defined?("genres:remap")
    Book.rebuild_search_index
    BookTag.delete_all
    @read = books(:one) # read by a club
    @unread = Book.create!(title: "Unread", author: "Nobody")
  end

  def run_task(name)
    Rake::Task[name].reenable
    capture_io { Rake::Task[name].invoke }
  end

  test "looks up only club books without a genre" do
    books(:two).tags << Tag.find_or_create_by!(name: "Law")
    asked = []
    lookup = ->(book) { asked << book; book.update!(source_categories: [ "History" ]) }

    out, = Books::FindCategories.stub(:call, lookup) { run_task("genres:find_for_club_books") }

    assert_equal [ @read ], asked
    assert_includes out, "1 tagged, 0 not found, 0 queued to try again in an hour, 0 gone"
  end

  test "one failed lookup doesn't stop the rest, and is tried again by the job" do
    lookup = ->(book) { raise Books::FindCategories::LookupFailed if book == @read }
    out, = Books::FindCategories.stub(:call, lookup) { run_task("genres:find_for_club_books") }
    assert_includes out, "0 tagged, 1 not found, 1 queued to try again in an hour, 0 gone"
    assert_enqueued_jobs 1, only: FindBookGenresJob
    assert_enqueued_with job: FindBookGenresJob, args: [ @read.id ]
  end

  test "a book deleted during the run doesn't stop the rest" do
    lookup = ->(book) { book == @read ? Book.find(book.id).destroy! : book.update!(source_categories: [ "Law" ]) }
    out, = Books::FindCategories.stub(:call, lookup) { run_task("genres:find_for_club_books") }
    assert_includes out, "1 tagged, 0 not found, 0 queued to try again in an hour, 1 gone"
  end

  test "leaves out books whose genres an admin removed" do
    [ @read, books(:two) ].each { |book| book.update!(genres_curated: true) }
    out, = Books::FindCategories.stub(:call, ->(_) { flunk "looked up" }) { run_task("genres:find_for_club_books") }
    assert_includes out, "0 club books had no genre"

    out, = run_task("genres:missing")
    assert_not_includes out, @read.title
  end

  test "lists club books without a genre" do
    @read.update!(source_categories: [ "Foreign" ])
    out, = run_task("genres:missing")
    assert_includes out, "#{@read.id},#{@read.title},#{@read.author},1,Foreign"
    assert_not_includes out, "Unread"
  end

  test "derives genres again from the saved categories" do
    @unread.update_columns(source_categories: [ "Poetry" ])
    out, = run_task("genres:remap")
    assert_equal [ "Poetry" ], @unread.tags.pluck(:name)
    assert_includes out, "Derived genres for 1 books"
  end

  test "deriving again uses categories saved after the batch was read, and skips deleted books" do
    first, changed, deleted = %w[First Changed Deleted].map do |title|
      Book.create!(title: title, author: "Nobody", source_categories: [ "Poetry" ])
    end
    assign = Books::AssignGenres.method(:call)
    # All three books are loaded by the time the first one is done.
    assign_and_edit = lambda do |book|
      if book == first
        Book.find(changed.id).update!(source_categories: [ "History" ])
        Book.find(deleted.id).destroy!
      end
      assign.call(book)
    end

    out, = Books::AssignGenres.stub(:call, assign_and_edit) { run_task("genres:remap") }

    assert_equal [ "History" ], changed.reload.tags.pluck(:name)
    assert_includes out, "Derived genres for 2 books"
  end
end
