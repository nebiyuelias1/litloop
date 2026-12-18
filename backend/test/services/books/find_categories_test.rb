require "test_helper"

class Books::FindCategoriesTest < ActiveSupport::TestCase
  FakeFinder = Struct.new(:results, :complete?)

  setup do
    Book.rebuild_search_index
    @book = Book.create!(title: "Dune", author: "Frank Herbert", isbn: "9780441172719")
  end

  def find_categories(*results, complete: true)
    Books::FindCategories.new(@book, finder: FakeFinder.new(results, complete)).call
  end

  def result(**attrs) = BookLookup::Result.new(title: "Dune", author: "Frank Herbert", categories: [ "Science fiction" ], **attrs)

  # Answers like a finder, after something else changed the book.
  def finder_during(&change)
    finder = FakeFinder.new([ result ], true)
    finder.define_singleton_method(:results) { change.call; super() }
    finder
  end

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

  test "an unrelated result with the same ISBN as a matching one adds nothing" do
    cookbook = result(title: "African Kitchen", author: "Kurumi Shiratori", isbn: @book.isbn, categories: [ "Cooking" ])
    provider = ->(found) { Class.new { define_method(:initialize) { |**| }; define_method(:search) { [ found ] } } }
    finder = BookLookup::Finder.new(title: "Dune", providers: [ provider.(result(isbn: @book.isbn, categories: nil)), provider.(cookbook) ])

    assert_nil Books::FindCategories.new(@book, finder: finder).call
    assert_empty @book.reload.source_categories
  end

  test "combines every matching result's categories" do
    assert_equal [ "Accessible book", "Science fiction" ],
      find_categories(result(categories: nil), result(categories: [ "Accessible book" ]), result)
  end

  test "a longer title only counts when the exact one gives no genre" do
    companion = result(title: "Dune: The Cookbook", categories: [ "Cooking", "Food", "Travel" ])
    assert_equal [ "Science fiction" ], find_categories(companion, result)

    @book.update!(source_categories: [])
    edition = result(title: "Dune: A Novel")
    assert_equal [ "Accessible book", "Science fiction" ], find_categories(edition, result(categories: [ "Accessible book" ]))
  end

  test "keeps changes made to the book during the lookup" do
    finder = finder_during { Book.find(@book.id).update!(description: "Edited", source_categories: [ "Law" ]) }
    assert_equal [ "Law", "Science fiction" ], Books::FindCategories.new(@book, finder: finder).call
    assert_equal "Edited", @book.reload.description
  end

  test "ignores results that no longer match a book renamed during the lookup" do
    finder = finder_during { Book.find(@book.id).update!(title: "Zebrawood", author: "Someone Else") }
    assert_nil Books::FindCategories.new(@book, finder: finder).call
    assert_empty Book.full_text_search("Dune").where(id: @book.id)
    assert_includes Book.full_text_search("Zebrawood"), @book
  end

  test "a book deleted during the lookup is skipped" do
    finder = finder_during { Book.find(@book.id).destroy! }
    assert_nil Books::FindCategories.new(@book, finder: finder).call
  end

  test "nothing found is final only when every provider answered" do
    assert_nil find_categories
    assert_raises(Books::FindCategories::LookupFailed) { find_categories(complete: false) }
    assert_equal [ "Science fiction" ], find_categories(result, complete: false)
  end

  test "a partial answer without a specific genre is saved, and tried again" do
    [ "Accessible book", "Fiction" ].each do |category|
      @book.update!(source_categories: [])
      partial = result(categories: [ category ])
      assert_raises(Books::FindCategories::LookupFailed) { find_categories(partial, complete: false) }
      assert_equal [ category ], @book.reload.source_categories
      assert_equal [ category ], find_categories(partial)
    end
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
