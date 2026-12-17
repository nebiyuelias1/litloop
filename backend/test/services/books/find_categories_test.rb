require "test_helper"

class Books::FindCategoriesTest < ActiveSupport::TestCase
  FakeFinder = Struct.new(:find, :complete?)

  setup do
    Book.rebuild_search_index
    @book = Book.create!(title: "Dune", author: "Frank Herbert", isbn: "9780441172719")
  end

  def find_categories(*results, complete: true)
    Books::FindCategories.new(@book, finder: FakeFinder.new(results.presence, complete)).call
  end

  def result(**attrs) = BookLookup::Result.new(title: "Dune", author: "Frank Herbert", categories: [ "Science fiction" ], **attrs)

  test "saves the categories and tags the genres" do
    assert_equal [ "Science fiction" ], find_categories(result)
    assert_equal [ "Science Fiction & Fantasy" ], @book.reload.tags.pluck(:name)
  end

  test "adds to categories the book already has" do
    @book.update!(source_categories: [ "Foreign" ])
    assert_equal [ "Foreign", "Science fiction" ], find_categories(result)
  end

  test "skips results for other books, even with the same ISBN" do
    cookbook = result(title: "African Kitchen", author: "Kurumi Shiratori", isbn: @book.isbn, categories: [ "Cooking" ])
    other_author = result(author: "Someone Else", categories: [ "Poetry" ])

    assert_nil find_categories(cookbook, other_author)
    assert_empty @book.reload.source_categories
  end

  test "uses the first matching result that has categories" do
    assert_equal [ "Science fiction" ], find_categories(result(categories: nil), result)
  end

  test "nothing found is final only when every provider answered" do
    assert_nil find_categories
    assert_raises(Books::FindCategories::LookupFailed) { find_categories(complete: false) }
    assert_equal [ "Science fiction" ], find_categories(result, complete: false)
  end

  test "a book missing fields that are required now still gets categories" do
    @book.update_columns(author: nil)
    @book.reload
    # Without an author the title alone is too weak a match.
    assert_nil find_categories(result)

    @book.update_columns(title: "Dune", author: "Frank Herbert", country_of_origin: "XX")
    @book.reload
    assert_equal [ "Science fiction" ], find_categories(result)
  end
end
