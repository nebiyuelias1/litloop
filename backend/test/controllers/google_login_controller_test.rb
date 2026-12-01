require "test_helper"

class GoogleLoginControllerTest < ActionDispatch::IntegrationTest
  WEB_CLIENT_ID = "web-client.apps.googleusercontent.com"
  NEW_APP_UA = "LitLoop google-sign-in; Mozilla/5.0 (iPhone) Hotwire Native iOS; bridge-components: [tab-bar]"
  OLD_APP_UA = "Mozilla/5.0 (iPhone) Hotwire Native iOS; bridge-components: [tab-bar]"

  CLAIMS = {
    "sub" => "google-sub-1",
    "email" => "new.reader@example.com",
    "email_verified" => true,
    "name" => "New Reader",
    "picture" => "https://lh3.googleusercontent.com/a/photo"
  }.freeze

  setup do
    @old_client_id = ENV["GOOGLE_CLIENT_ID"]
    ENV["GOOGLE_CLIENT_ID"] = WEB_CLIENT_ID
  end

  teardown do
    ENV["GOOGLE_CLIENT_ID"] = @old_client_id
  end

  test "web POST validates against the session nonce and consumes it" do
    nonce = issue_nonce
    calls = []
    validator = ->(**kwargs) { calls << kwargs; CLAIMS }

    GoogleOidcValidator.stub(:validate, validator) do
      assert_difference("User.count", 1) do
        post google_login_oidc_url, params: { id_token: "token" }
      end
    end

    assert_response :success
    assert_equal "ok", response.parsed_body["status"]
    assert_equal nonce, calls.first[:nonce]
    assert_nil session[:google_oidc_nonce]
    assert TelegramSignInNonce.exists?(nonce: nonce)
  end

  test "web POST without a session nonce is rejected" do
    GoogleOidcValidator.stub(:validate, CLAIMS) do
      post google_login_oidc_url, params: { id_token: "token" }, as: :json
    end

    assert_response :unauthorized
    assert_equal "error", response.parsed_body["status"]
  end

  test "native GET signs in with the session nonce and creates the user" do
    nonce = issue_nonce(user_agent: NEW_APP_UA)
    calls = []
    validator = ->(**kwargs) { calls << kwargs; CLAIMS }

    GoogleOidcValidator.stub(:validate, validator) do
      assert_difference("User.count", 1) do
        get google_login_oidc_url, params: { id_token: "token" }, headers: { "User-Agent" => NEW_APP_UA }
      end
    end

    assert_redirected_to root_path
    assert_equal nonce, calls.first[:nonce]
    user = User.find_by(google_uid: "google-sub-1")
    assert_equal "new.reader@example.com", user.email
    assert_equal "New Reader", user.name
    assert user.confirmed?
  end

  test "the app loading the sign-in URL twice still ends signed in, without an error" do
    issue_nonce(user_agent: NEW_APP_UA)
    GoogleOidcValidator.stub(:validate, CLAIMS) do
      2.times { get google_login_oidc_url, params: { id_token: "token" }, headers: { "User-Agent" => NEW_APP_UA } }
    end

    assert_redirected_to root_path
    assert_nil flash[:alert]
  end

    test "GET without a session nonce cannot sign anyone in (login CSRF)" do
    # e.g. a link carrying an attacker's id_token opened in the victim's browser
    GoogleOidcValidator.stub(:validate, CLAIMS) do
      assert_no_difference("User.count") do
        get google_login_oidc_url, params: { id_token: "attacker-token" }
      end
    end

    assert_redirected_to new_user_session_path
    assert_equal I18n.t("auth.google.failed"), flash[:alert]
  end

  test "the apps' SDK-failure route shows the sign-in failure message" do
    issue_nonce(user_agent: NEW_APP_UA)
    get google_login_oidc_url, params: { error: "sdk" }, headers: { "User-Agent" => NEW_APP_UA }

    assert_redirected_to new_user_session_path
    assert_equal I18n.t("auth.google.failed"), flash[:alert]
    assert session[:google_oidc_nonce].present?, "a failed attempt must not burn the nonce"
  end

    test "a token can only be used once" do
    issue_nonce
    GoogleOidcValidator.stub(:validate, CLAIMS) do
      post google_login_oidc_url, params: { id_token: "token" }
      assert_response :success
      post google_login_oidc_url, params: { id_token: "token" }
    end

    assert_response :unauthorized
  end

  test "an email that cannot be linked tells the person to use their password" do
    User.create!(name: "Email Reader", email: "new.reader@example.com", password: "password123", confirmed_at: Time.current)
    issue_nonce

    GoogleOidcValidator.stub(:validate, CLAIMS) do
      assert_no_difference("User.count") do
        post google_login_oidc_url, params: { id_token: "token" }
      end
    end

    assert_response :unauthorized
    assert_equal I18n.t("auth.google.account_exists"), response.parsed_body["error"]
  end

  test "the login page shows the web button with a nonce" do
    get new_user_session_url

    assert_select "[data-controller='google-signin'][data-google-signin-nonce-value]"
    assert session[:google_oidc_nonce].present?
  end

  test "app builds that support it get the native button carrying the nonce" do
    get new_user_session_url, headers: { "User-Agent" => NEW_APP_UA }

    assert_select "a[href='litloop://google-login?nonce=#{session[:google_oidc_nonce]}']"
  end

  test "app builds released before Google sign-in get no button" do
    get new_user_session_url, headers: { "User-Agent" => OLD_APP_UA }

    assert_select "a[href^='litloop://google-login']", count: 0
    assert_select "[data-controller='google-signin']", count: 0
  end

  test "no button when Google is not configured" do
    ENV["GOOGLE_CLIENT_ID"] = nil
    get new_user_session_url

    assert_select "[data-controller='google-signin']", count: 0
  end

  test "repeated Google sign-in attempts are rate limited" do
    AuthRateLimited.store = ActiveSupport::Cache::MemoryStore.new
    10.times do
      get google_login_oidc_url, params: { id_token: "junk" }
      assert_equal I18n.t("auth.google.failed"), flash[:alert]
    end
    get google_login_oidc_url, params: { id_token: "junk" }

    assert_redirected_to new_user_session_path
    assert_equal I18n.t("auth.rate_limited"), flash[:alert]
  ensure
    AuthRateLimited.store = nil
  end

  private

  def issue_nonce(user_agent: nil)
    get new_user_session_url, headers: user_agent ? { "User-Agent" => user_agent } : {}
    session[:google_oidc_nonce].tap { |nonce| assert nonce.present?, "login page should issue a nonce" }
  end
end
