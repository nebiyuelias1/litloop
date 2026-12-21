require "test_helper"

class Admin::ClubGenresControllerTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  setup do
    Book.rebuild_search_index
    BookTag.delete_all
    books(:one).update!(source_categories: [ "History" ])
    sign_in users(:one)
  end

  test "only for admins" do
    sign_out :user
    sign_in users(:two)
    get admin_club_genres_path
    assert_redirected_to root_path
  end

  test "shows genres overall and by club, and the books left to tag" do
    BookRead.update_all(meetup_time: 1.week.ago)

    get admin_club_genres_path

    assert_response :success
    assert_select "a.navigation__link", text: "Club genres"
    assert_select "#genres_coverage", /1 of 2\s+club reads have a genre\s+\(50%\)/
    assert_select "#genres_overall tbody tr", 1
    assert_select "#genres_by_club a", text: book_clubs(:one).name
    assert_select "#genres_missing a[href='#{edit_admin_book_path(books(:two))}']", text: "Sample Book Two"
  end

  test "works before any club has read a book" do
    BookRead.destroy_all
    get admin_club_genres_path
    assert_select ".genres-body", /No club has finished a book yet/
  end

  test "a genre added in the book admin counts as picked by hand" do
    patch admin_book_path(books(:two)), params: { book: { tag_ids: [ "", Tag.find_or_create_by!(name: "Poetry").id ] } }
    assert_equal [ "manual" ], books(:two).book_tags.reload.map(&:source)
  end
end
