require "test_helper"

class Admin::BooksControllerTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  setup do
    Book.rebuild_search_index
    sign_in users(:one)
    @book = Book.create!(title: "Don Camillo", author: "Giovanni Guareschi", source_categories: [ "Law" ])
    @law = Tag.find_by!(name: "Law")
    @art = Tag.create!(name: "Art")
  end

  test "the book form lists tags by name, in order, with the book's own selected" do
    get edit_admin_book_path(@book)

    assert_response :success
    names = css_select("select[name='book[tag_ids][]'] option").map(&:text)
    assert_equal Tag.order(:name).pluck(:name), names
    assert_select "select[name='book[tag_ids][]'] option[selected]", text: "Law", count: 1
  end

  test "saving the book form changes its tags" do
    patch admin_book_path(@book), params: { book: { tag_ids: [ "", @art.id.to_s ] } }

    assert_redirected_to admin_book_path(@book)
    assert_equal [ @art ], @book.reload.tags.to_a
    follow_redirect!
    assert_select "td", text: "Art"
  end

  test "book tags are shown and edited by name" do
    book_tag = @book.book_tags.sole

    get admin_book_tags_path
    assert_select "td", text: "Law"

    get edit_admin_book_tag_path(book_tag)
    assert_select "h1", text: /Law on Don Camillo/
    assert_equal Tag.order(:name).pluck(:name), css_select("select[name='book_tag[tag_id]'] option").map(&:text).compact_blank
  end

  test "a book tag saved without a tag or book shows the form again" do
    book_tag = @book.book_tags.sole

    %i[tag_id book_id].each do |field|
      patch admin_book_tag_path(book_tag), params: { book_tag: { field => "" } }
      assert_response :unprocessable_content
      assert_select "#error_explanation"
    end
    assert_equal @law, book_tag.reload.tag
  end
end
