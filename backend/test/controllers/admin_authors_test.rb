require "test_helper"

class AdminAuthorsTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  setup do
    sign_in users(:one) # admin
    @book = Book.create!(title: "Things Fall Apart", author: "Chinua Achebe")
    @author = @book.authors.sole
  end

  test "lists, shows and updates authors" do
    get admin_authors_url
    assert_response :success
    assert_match "Chinua Achebe", response.body

    get admin_author_url(@author)
    assert_response :success

    patch admin_author_url(@author), params: { author: { gender: "man", country_code: "NG" } }
    assert @author.reload.gender_man?
    assert_equal "NG", @author.country_code
  end

  test "the book admin edits its authors" do
    get edit_admin_book_url(@book)
    assert_response :success
    assert_select "select[name='book[author_ids][]']"
  end

  test "authors picked in the book form win over the author text" do
    picked = Author.create!(name: "Tayeb Salih")
    text = "al-Ṭayyib Ṣāliḥ, Tayeb Salih"

    assert_no_difference -> { Author.count } do
      post admin_books_url, params: { book: { title: "Season of Migration", author: text, author_ids: [ "", picked.id ] } }
    end
    created = Book.find_by!(title: "Season of Migration")
    assert_equal [ picked ], created.authors.to_a

    patch admin_book_url(@book), params: { book: { author: text, author_ids: [ "", picked.id ] } }
    assert_equal [ picked ], @book.reload.authors.to_a
  end

  test "the book form follows the author text when the picked authors didn't change" do
    patch admin_book_url(@book), params: { book: { author: "Wole Soyinka", author_ids: [ "", @author.id ] } }
    assert_equal [ "Wole Soyinka" ], @book.reload.authors.map(&:name)

    post admin_books_url, params: { book: { title: "New", author: "Buchi Emecheta", author_ids: [ "" ] } }
    assert_equal [ "Buchi Emecheta" ], Book.find_by!(title: "New").authors.map(&:name)
  end

  test "the book admin edits the fallback country" do
    get edit_admin_book_url(@book)
    assert_select "select[name='book[country_of_origin]']"
    patch admin_book_url(@book), params: { book: { country_of_origin: "NG" } }
    assert_equal [ "NG" ], @book.reload.country_codes
  end
end
