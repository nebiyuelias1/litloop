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

  test "a genre an admin changes or removes is not put back" do
    @book.update!(source_categories: [ "Law", "Business" ])
    @book.update!(tag_ids: [ Tag.find_by!(name: "Law").id ]) # as the book form does
    @book.update!(source_categories: [ "Law", "Business", "Laws" ])
    assert_equal [ [ "Law", "auto" ] ], genres

    @book.book_tags.reload.sole.destroy!
    Books::AssignGenres.call(@book)
    assert_empty genres
  end

  test "an automatic genre an admin edits becomes picked by hand" do
    [ "Poetry", "አማርኛ" ].each do |name|
      book = Book.create!(title: "Edited to #{name}", author: "A", source_categories: [ "Law" ])
      book.book_tags.reload.sole.update!(tag: Tag.find_or_create_by!(name: name))
      book.update!(source_categories: [ "Law", "Laws" ])
      assert_equal [ [ name, "manual" ] ], book.book_tags.reload.joins(:tag).pluck("tags.name", "book_tags.source")
    end
  end

  test "removing a tag that isn't a genre doesn't stop automatic genres" do
    @book.tags << Tag.create!(name: "አማርኛ")
    @book.update!(tag_ids: [])
    @book.update!(source_categories: [ "Law" ])
    assert_equal [ [ "Law", "auto" ] ], genres
  end

  test "an automatic genre that left the list goes away" do
    BookTag.create!(book: @book, tag: Tag.create!(name: "Travel & Food"), source: :auto)
    @book.update!(source_categories: [ "Travel" ])
    assert_equal [ [ "Food & Travel", "auto" ] ], genres
  end

  test "a long joined catalogue category is kept whole" do
    category = ([ "Place name" ] * 30 + [ "Law" ]).join("|")
    @book.update!(source_categories: [ category ])
    assert_equal [ category ], @book.reload.source_categories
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
