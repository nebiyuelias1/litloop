require "test_helper"

class BooksSearchDedupeTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers
  include ActiveJob::TestHelper

  setup do
    Book.rebuild_search_index
    @oromay = Book.create!(title: "ኦሮማይ", author: "በዓሉ ግርማ")
    sign_in users(:one)
  end

  def stub_lookup(results, &block)
    BookLookup.stub(:search, results, &block)
  end

  test "an external result already in the catalogue shows as the catalogue book" do
    external = [
      BookLookup::Result.new(title: "ኦሮማይ።", author: "በአሉ ግርማ", source: "google_books"),
      BookLookup::Result.new(title: "Dune", author: "Frank Herbert", source: "google_books")
    ]
    stub_lookup(external) do
      get books_search_path(query: "ኦሮ", format: :json)
    end

    books = response.parsed_body
    assert_equal [ @oromay.id ], books.select { |b| b["persisted"] }.map { |b| b["id"] }
    assert_equal [ "Dune" ], books.reject { |b| b["persisted"] }.map { |b| b["title"] }
  end

  test "catalogue duplicates with the same title and author show once" do
    copy = Book.create!(title: "ኦሮማይ።", author: "በዓሉ ግርማ")
    other = Book.create!(title: "ኦሮማይ", author: Book::UNKNOWN_AUTHOR)

    stub_lookup([]) { get books_search_path(query: "ኦሮማይ", format: :json) }

    ids = response.parsed_body.map { |b| b["id"] }
    assert_equal 1, (ids & [ @oromay.id, copy.id ]).size
    assert_includes ids, other.id
  end

  test "saving a book we already have returns the existing one" do
    assert_no_enqueued_jobs only: FindBookGenresJob do
      assert_no_difference -> { Book.count } do
        post books_path(format: :json), params: { book: { title: "ኦሮማይ።", author: "በአሉ ግርማ" } }
      end
    end
    assert_response :ok
    assert_equal @oromay.id, response.parsed_body["id"]

    assert_no_difference -> { Book.count } do
      post books_path, params: { book: { title: "ኦሮማይ", author: "በዓሉ ግርማ" } }
    end
    assert_redirected_to book_path(@oromay)
  end

  test "a new book is still created, and its genres are looked up" do
    assert_difference -> { Book.count }, 1 do
      post books_path(format: :json), params: { book: { title: "Dune", author: "Frank Herbert" } }
    end
    assert_enqueued_with job: FindBookGenresJob, args: [ Book.last.id ]
    assert_response :created
  end
end
