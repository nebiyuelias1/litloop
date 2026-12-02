require "test_helper"

class UsersControllerTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  setup do
    @me = users(:one)
    @other = users(:two)
  end

  test "profiles require sign-in" do
    get user_path(@other)
    assert_redirected_to new_user_session_path
  end

  test "own profile shows the masked email and account controls" do
    sign_in @me
    get profile_path

    assert_response :success
    assert_select "h1", text: @me.to_s
    assert_includes response.body, @me.anonymized_email
    assert_select "a[href=?]", edit_user_registration_path
  end

  test "someone else's profile shows them, without their email or account controls" do
    sign_in @me
    get user_path(@other)

    assert_response :success
    assert_select "h1", text: @other.to_s
    assert_not_includes response.body, @other.anonymized_email
    assert_select "a[href=?]", edit_user_registration_path, count: 0
    assert_select "form[action=?]", destroy_user_session_path, count: 0
  end

  test "profile lists the user's reviews, clubs and bookshelf" do
    sign_in @me
    get user_path(@other)

    assert_includes response.body, reviews(:two).body
    assert_select "a[href=?]", book_club_path(book_clubs(:two))
    assert_select "a[href=?]", book_path(books(:two))
  end

  test "private clubs only show to viewers who can see them" do
    secret = BookClub.create!(name: "Secret Circle", owner: @other, is_private: true,
                              application_form_url: "https://example.com/apply")

    sign_in users(:three)
    get user_path(@other)
    assert_not_includes response.body, "Secret Circle"

    BookClubMember.create!(user: users(:three), book_club: secret)
    get user_path(@other)
    assert_includes response.body, "Secret Circle"
  end

  test "avatars link to the member's profile" do
    sign_in @me
    get book_path(books(:two))

    assert_select "a[href=?][aria-label]", user_path(@other)
  end
end
