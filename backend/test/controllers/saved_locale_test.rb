require "test_helper"

class SavedLocaleTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  NATIVE = { "User-Agent" => "Hotwire Native Android; bridge-components: [session tab-bar]" }.freeze

  setup do
    @me = users(:one)
  end

  test "pages without ?locale open in the member's saved language" do
    @me.update_column(:locale, "am")
    sign_in @me
    get edit_user_registration_path

    assert_select "h1", text: "ቅንብሮች"
    # Links don't repeat the language they'd fall back to anyway
    assert_select "a[href=?]", privacy_path
  end

  test "?locale still wins for one page, and its links keep it" do
    @me.update_column(:locale, "am")
    sign_in @me
    get edit_user_registration_path(locale: "en")

    assert_select "h1", text: "Settings"
    assert_select "a[href=?]", privacy_path(locale: "en")
    assert_equal "am", @me.reload.locale
  end

  test "choosing a language saves it and drops the flag from the URL" do
    sign_in @me
    get edit_user_registration_path(locale: "zh-TW", choose_locale: 1)

    assert_redirected_to edit_user_registration_path(locale: "zh-TW")
    assert_equal "zh-TW", @me.reload.locale

    get book_clubs_path
    assert_equal :"zh-TW", I18n.locale
  end

  test "choosing English over a saved language sticks on the next page" do
    @me.update_column(:locale, "am")
    sign_in @me
    get edit_user_registration_path(locale: "en", choose_locale: 1)
    follow_redirect!
    get edit_user_registration_path

    assert_select "h1", text: "Settings"
    assert_equal "en", @me.reload.locale
  end

  test "a ?locale link on its own doesn't change the saved language" do
    @me.update_column(:locale, "am")
    sign_in @me
    get book_clubs_path(locale: "zh-CN")

    assert_equal "am", @me.reload.locale
  end

  test "in the apps, a new language rebuilds the tabs" do
    sign_in @me
    get edit_user_registration_path(locale: "am", choose_locale: 1), headers: NATIVE.dup
    follow_redirect!(headers: NATIVE.dup)

    assert_select "[data-controller='bridge--session']"
  end

  test "guests can choose a language too; nothing is saved" do
    get new_user_session_path(locale: "am", choose_locale: 1)

    assert_redirected_to new_user_session_path(locale: "am")
  end

  test "new accounts keep the language they signed up in" do
    post user_registration_path(locale: "zh-CN"), params: { user: {
      name: "New Reader", email: "new-reader@example.com", password: "password123", password_confirmation: "password123"
    } }

    assert_equal "zh-CN", User.find_by(email: "new-reader@example.com").locale
  end
end
