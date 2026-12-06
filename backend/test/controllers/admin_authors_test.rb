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
end
