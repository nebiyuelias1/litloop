require "test_helper"

class Books::AssignGenresTest < ActiveSupport::TestCase
  setup do
    Book.rebuild_search_index
    @book = Book.create!(title: "Atomic Habits", author: "James Clear")
  end

  def genres = @book.book_tags.reload.joins(:tag).order("tags.name").pluck("tags.name", "book_tags.source")

  test "saving a book's categories tags it with their genres" do
    @book.update!(source_categories: [ "SELF-HELP / Personal Growth", "Psychology" ])

    assert_equal [ [ "Psychology", "auto" ], [ "Self-Help", "auto" ] ], genres
    assert_equal [ "SELF-HELP / Personal Growth", "Psychology" ], @book.reload.source_categories
  end

  test "new categories replace the genres given before" do
    @book.update!(source_categories: [ "Psychology" ])
    @book.update!(source_categories: [ "Business" ])
    assert_equal [ [ "Business", "auto" ] ], genres

    assert_no_difference(-> { BookTag.count }) { Books::AssignGenres.call(@book) }
  end

  test "a genre picked by hand is never changed" do
    @book.tags << Tag.find_or_create_by!(name: "Self-Help")
    @book.update!(source_categories: [ "Business" ])
    assert_equal [ [ "Self-Help", "manual" ] ], genres
  end

  test "tags that aren't genres stay, and don't stop the genres" do
    @book.tags << Tag.create!(name: "አማርኛ")
    @book.update!(source_categories: [ "Business" ])
    @book.update!(source_categories: [])
    assert_equal [ [ "አማርኛ", "manual" ] ], genres
  end

  test "categories are cleaned and capped" do
    @book.update!(source_categories: [ " Law ", "Law", "", nil ] + Array.new(200) { |i| "Place #{i}" })
    assert_equal "Law", @book.source_categories.first
    assert_equal 150, @book.source_categories.size

    @book.update!(source_categories: nil)
    assert_equal [], @book.reload.source_categories
  end
end
