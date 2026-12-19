require "test_helper"

class Books::ImportCategoriesTest < ActiveSupport::TestCase
  setup do
    Book.rebuild_search_index
    @book = Book.create!(title: "ኦሮማይ", author: "በዓሉ ግርማ", source: "Mereb", source_url: "https://mereb.example/1")
  end

  def import(*rows, **options) = Books::ImportCategories.new(rows, **options).call.to_h

  def row(**attrs)
    { title: "ኦሮማይ", source: "Mereb", url: "https://mereb.example/1", category: "Books|Fiction and Fantasy|Fiction" }.merge(attrs).stringify_keys
  end

  def genres = @book.reload.tags.pluck(:name)

  test "tags a book found by its link, even after its title changed" do
    @book.update!(title: "ኦሮማይ (ልብ ወለድ)")
    assert_equal 1, import(row)[:tagged]
    assert_equal [ "Fiction" ], genres
    assert_equal [ "Books|Fiction and Fantasy|Fiction" ], @book.source_categories
  end

  test "falls back to title and source" do
    @book.update!(source_url: nil)
    assert_equal 1, import(row(source: "Goodreads"), row(url: nil))[:tagged]
    assert_equal [ "Fiction" ], genres
  end

  test "leaves books that already have a genre, and can be run again" do
    import(row)
    assert_equal({ tagged: 0, no_genre: 0, already_tagged: 1, not_found: 0 }, import(row(category: "Law")))
    assert_equal [ "Fiction" ], genres
  end

  test "counts what it can't tag" do
    result = import(row(category: "Uncategorized"), row(title: "Unknown", url: "https://mereb.example/2"), row(category: ""))
    assert_equal({ tagged: 0, no_genre: 1, already_tagged: 0, not_found: 1 }, result)
  end

  test "a dry run changes nothing" do
    assert_equal 1, import(row, dry_run: true)[:tagged]
    assert_empty genres
  end
end
