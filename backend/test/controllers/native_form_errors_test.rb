require "test_helper"

# In the apps, sign in and sign up are full page loads (not Turbo forms), and
# Hotwire Native shows "Error loading page" for any error status. Their errors
# must come back as 200 there; browsers and Turbo requests keep the 422.
class NativeFormErrorsTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  NATIVE = { "User-Agent" => "Mozilla/5.0 (Linux; Android 15) Hotwire Native Android; bridge-components: [session tab-bar]" }.freeze

  test "a wrong password shows the sign-in page with its message in the apps" do
    post user_session_path, params: { user: { email: users(:one).email, password: "wrong" } }, headers: NATIVE

    assert_response :ok
    assert_select "form[action=?]", user_session_path
    assert_includes response.body, I18n.t("devise.failure.invalid", authentication_keys: "Email")
  end

  test "a wrong password stays 422 in browsers and for Turbo requests" do
    post user_session_path, params: { user: { email: users(:one).email, password: "wrong" } }
    assert_response :unprocessable_entity

    post user_session_path, params: { user: { email: users(:one).email, password: "wrong" } },
      headers: NATIVE.merge("X-Turbo-Request-Id" => "abc")
    assert_response :unprocessable_entity
  end

  test "sign-up errors show beside the fields in the apps" do
    post user_registration_path, params: { user: { name: "", email: "bad", password: "x", password_confirmation: "y" } }, headers: NATIVE

    assert_response :ok
    assert_select "form[action=?]", user_registration_path
    assert_select "[aria-invalid=true]"
  end

  test "sign-up errors stay 422 in browsers" do
    post user_registration_path, params: { user: { name: "", email: "bad", password: "x", password_confirmation: "y" } }
    assert_response :unprocessable_entity
  end

  test "JSON errors keep their 422 in the apps, so fetch() callers see the failure" do
    sign_in users(:one)
    post book_ratings_path(books(:one)), params: { rating: { score: 99 } }, as: :json,
      headers: { "User-Agent" => "Hotwire Native Android; bridge-components: [session]" }

    assert_response :unprocessable_content
  end
end
