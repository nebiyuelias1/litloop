require "test_helper"
require "rake"

class GenresRakeTest < ActiveSupport::TestCase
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
    assert_includes out, "1 tagged, 0 not found, 0 to try again later"
  end

  test "one failed lookup doesn't stop the rest" do
    lookup = ->(book) { raise Books::FindCategories::LookupFailed if book == @read }
    out, = Books::FindCategories.stub(:call, lookup) { run_task("genres:find_for_club_books") }
    assert_includes out, "0 tagged, 1 not found, 1 to try again later"
  end

  test "lists club books without a genre" do
    @read.update!(source_categories: [ "Foreign" ])
    out, = run_task("genres:missing")
    assert_includes out, "#{@read.id},#{@read.title},#{@read.author},1,Foreign"
    assert_not_includes out, "Unread"
  end

  test "derives genres again from the saved categories" do
    @unread.update_columns(source_categories: [ "Poetry" ])
    run_task("genres:remap")
    assert_equal [ "Poetry" ], @unread.tags.pluck(:name)
  end
end
