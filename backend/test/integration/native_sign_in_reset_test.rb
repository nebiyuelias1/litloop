require "test_helper"

# After a sign-in or sign-out, the first page tells the apps to rebuild their tab stacks
# (bridge--session), so earlier pages aren't left behind a Back button.
class NativeSignInResetTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  NATIVE = { "User-Agent" => "LitLoop iOS/1.0 Hotwire Native iOS; Turbo Native iOS" }.freeze
  # Builds that catch /session_changed list the session component.
  NATIVE_WITH_SESSION = {
    "User-Agent" => "LitLoop google-sign-in; Hotwire Native Android; Turbo Native Android; bridge-components: [tab-bar navigation-bar session]"
  }.freeze
  RESET = '[data-controller="bridge--session"]'.freeze

  test "the first page after an app sign-in resets the app's navigation, once" do
    sign_in_with_password(headers: NATIVE)
    follow_redirect!(headers: NATIVE.dup)
    assert_response :success
    assert_select RESET, count: 1

    get root_path, headers: NATIVE
    assert_select RESET, count: 0
  end

  test "the website never gets the reset" do
    sign_in_with_password
    follow_redirect!
    assert_response :success
    assert_select RESET, count: 0

    # Nor does an app page rendered later in the same session.
    get root_path, headers: NATIVE
    assert_select RESET, count: 0
  end

  test "the first page after an app sign-out resets the app's navigation, once" do
    sign_in users(:one)
    get root_path, headers: NATIVE
    assert_select RESET, count: 0

    delete destroy_user_session_path, headers: NATIVE
    assert_response :redirect
    # Home, then the tour (this test client hasn't seen it): redirects keep it.
    follow_redirect!(headers: NATIVE.dup) while response.redirect?
    assert_response :success
    assert_select RESET, count: 1

    get new_user_session_path, headers: NATIVE
    assert_select RESET, count: 0
  end

  test "apps with the session component sign in via /session_changed, so the landing page loads once" do
    sign_in_with_password(headers: NATIVE_WITH_SESSION)
    assert_redirected_to session_changed_path(to: root_path)

    # The app catches that URL; the next page it loads doesn't reset again.
    get root_path, headers: NATIVE_WITH_SESSION
    assert_select RESET, count: 0
  end

  # The app then reloads every tab at once; they must share one token.
  test "sign-in and sign-out already set the session's CSRF token" do
    sign_in_with_password(headers: NATIVE_WITH_SESSION)
    assert session[:_csrf_token].present?

    delete destroy_user_session_path, headers: NATIVE_WITH_SESSION
    assert session[:_csrf_token].present?
  end

  test "the Profile tab's launch redirect isn't where sign-in returns to" do
    get profile_path, headers: NATIVE_WITH_SESSION
    assert_redirected_to new_user_session_path

    sign_in_with_password(headers: NATIVE_WITH_SESSION)
    assert_redirected_to session_changed_path(to: root_path)
  end

  test "on the website, sign-in still returns to the profile it was asked for" do
    get profile_path
    sign_in_with_password
    assert_redirected_to profile_path
  end

  test "apps with the session component sign out via /session_changed" do
    sign_in users(:one)
    delete destroy_user_session_path, headers: NATIVE_WITH_SESSION
    assert_redirected_to session_changed_path(to: root_path)
  end

  # Every tab reloads at once; the message must not land on whichever is first.
  test "the sign-out message shows on the landing page, not another tab's sign-in page" do
    get onboarding_path, headers: NATIVE_WITH_SESSION # this install has seen the tour
    sign_in users(:one)
    delete destroy_user_session_path, headers: NATIVE_WITH_SESSION
    assert_redirected_to session_changed_path(to: root_path)

    get new_user_session_path, headers: NATIVE_WITH_SESSION
    assert_no_match I18n.t("devise.sessions.signed_out"), response.body

    get root_path, headers: NATIVE_WITH_SESSION
    assert_response :success
    assert_match I18n.t("devise.sessions.signed_out"), response.body

    get root_path, headers: NATIVE_WITH_SESSION
    assert_no_match I18n.t("devise.sessions.signed_out"), response.body
  end

  test "a held message doesn't turn up much later" do
    get onboarding_path, headers: NATIVE_WITH_SESSION
    sign_in users(:one)
    delete destroy_user_session_path, headers: NATIVE_WITH_SESSION

    travel 2.minutes do
      get root_path, headers: NATIVE_WITH_SESSION
      assert_response :success
      assert_no_match I18n.t("devise.sessions.signed_out"), response.body
    end
  end

  test "if /session_changed loads, it asks the app to rebuild and open the landing page" do
    get session_changed_path(to: "/book_clubs"), headers: NATIVE_WITH_SESSION
    assert_response :success
    assert_select "#{RESET}[data-bridge--session-url-value='/book_clubs']", count: 1
  end

  test "/session_changed only opens pages on this site" do
    [ "https://evil.example", "//evil.example", "/\\evil.example", "" ].each do |to|
      get session_changed_path(to: to), headers: NATIVE_WITH_SESSION
      assert_select "#{RESET}[data-bridge--session-url-value='/']", count: 1
    end
  end

  test "the website is sent straight on from /session_changed" do
    get session_changed_path(to: "/book_clubs")
    assert_redirected_to "/book_clubs"
  end

  test "an already signed-in app page doesn't reset" do
    sign_in users(:one)
    get root_path, headers: NATIVE
    assert_response :success
    assert_select RESET, count: 0
  end

  # --- Review fixes ---

  NATIVE_WITHOUT_SESSION = {
    "User-Agent" => "LitLoop google-sign-in; Hotwire Native Android; Turbo Native Android; bridge-components: [tab-bar navigation-bar]"
  }.freeze

  test "a signed-in app user sent away from the sign-in page doesn't reset the app" do
    sign_in users(:one)
    get new_user_session_path, headers: NATIVE_WITH_SESSION
    assert_redirected_to root_path
  end

  test "signing in again as whoever is already signed in doesn't reset the app" do
    sign_in users(:one)
    post user_session_path,
      params: { user: { email: users(:one).email, password: "password123" } },
      headers: NATIVE_WITH_SESSION
    assert_redirected_to root_path

    get root_path, headers: NATIVE_WITH_SESSION
    assert_select RESET, count: 0
  end

  test "builds without the session component still return to the profile after signing in" do
    get profile_path, headers: NATIVE_WITHOUT_SESSION
    assert_redirected_to new_user_session_path

    sign_in_with_password(headers: NATIVE_WITHOUT_SESSION)
    assert_redirected_to profile_path
  end

  test "a component merely named like session doesn't count" do
    headers = { "User-Agent" => "Hotwire Native Android; bridge-components: [tab-bar session-sync]" }
    sign_in_with_password(headers: headers)
    assert_redirected_to root_path
  end

  test "builds without the session component are sent straight on from /session_changed" do
    get session_changed_path(to: "/book_clubs"), headers: NATIVE_WITHOUT_SESSION
    assert_redirected_to "/book_clubs"
  end

  test "/session_changed rejects whitespace and control characters, which URL parsers drop" do
    [ "/\t/evil.example", "/\n/evil.example", "/ /evil.example", "/\x00/evil.example" ].each do |to|
      get session_changed_path(to: to), headers: NATIVE_WITH_SESSION
      assert_select "#{RESET}[data-bridge--session-url-value='/']", 1, "accepted #{to.inspect}"
    end
    get session_changed_path(to: "/book_clubs?page=2"), headers: NATIVE_WITH_SESSION
    assert_select "#{RESET}[data-bridge--session-url-value=?]", "/book_clubs?page=2"
  end

  test "the reset element is left out of Turbo's page snapshots" do
    get session_changed_path(to: "/"), headers: NATIVE_WITH_SESSION
    assert_select "#{RESET}[data-turbo-temporary]", 1
  end

  # The tabs reload at once and each writes the session back; values a tab
  # makes itself could be lost, so sign-out makes them first.
  test "sign-out already makes the sign-in nonces and CSRF token the tabs need" do
    sign_in users(:one)
    delete destroy_user_session_path, headers: NATIVE_WITH_SESSION
    assert session[:google_oidc_nonce].present?
    assert session[:telegram_oidc_nonce].present?
    assert session[:_csrf_token].present?
  end

  test "a held message lives in its own cookie, not the session the tabs write back" do
    get onboarding_path, headers: NATIVE_WITH_SESSION
    sign_in users(:one)
    delete destroy_user_session_path, headers: NATIVE_WITH_SESSION
    assert cookies[:landing_flash].present?
    assert_nil session[:flash_for_landing_page]
  end

  test "a held message waits out a redirecting landing page" do
    sign_in users(:one)
    delete destroy_user_session_path, headers: NATIVE_WITH_SESSION # this install hasn't seen the tour

    get root_path, headers: NATIVE_WITH_SESSION
    assert_redirected_to onboarding_path
    follow_redirect!(headers: NATIVE_WITH_SESSION.dup)
    get root_path, headers: NATIVE_WITH_SESSION
    assert_response :success
    assert_match I18n.t("devise.sessions.signed_out"), response.body
  end

  test "a held message matches the landing page whatever its language parameter" do
    get onboarding_path, headers: NATIVE_WITH_SESSION
    sign_in users(:one)
    delete destroy_user_session_path(locale: "am"), headers: NATIVE_WITH_SESSION
    get root_path(locale: "am"), headers: NATIVE_WITH_SESSION
    assert_match I18n.t("devise.sessions.signed_out", locale: :am), response.body
  end

  test "older builds that get the reset on the landing page see its message after the reload" do
    get onboarding_path, headers: NATIVE
    sign_in_with_password(headers: NATIVE)
    follow_redirect!(headers: NATIVE.dup)
    assert_select RESET, count: 1
    assert_no_match I18n.t("devise.sessions.signed_in"), response.body

    get root_path, headers: NATIVE # the reload
    assert_match I18n.t("devise.sessions.signed_in"), response.body
  end

  test "website sign-ins don't leave the app's reset flag in the session" do
    sign_in_with_password
    assert_nil session[:reset_native_navigation]
  end

  private

  def sign_in_with_password(headers: {})
    post user_session_path,
      params: { user: { email: users(:one).email, password: "password123" } },
      headers: headers
    assert_response :redirect
  end
end
