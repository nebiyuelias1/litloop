require "application_system_test_case"

# The other system tests sign in with login_as, which skips the form.
class AuthTest < ApplicationSystemTestCase
  test "signing in through the form, then signing out from Settings" do
    user = users(:one)

    visit new_user_session_path
    fill_in "Email", with: user.email
    fill_in "Password", with: "password123"
    click_on "Sign in"
    assert_no_button "Sign in"

    visit edit_user_registration_path
    click_on "Sign out"
    assert_no_button "Sign out"

    visit edit_user_registration_path
    assert_current_path new_user_session_path
  end
end
