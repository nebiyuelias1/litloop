require "test_helper"

class GoogleLoginControllerTest < ActionDispatch::IntegrationTest
  CLAIMS = {
    "sub" => "google-sub-1",
    "email" => "new.reader@example.com",
    "email_verified" => true,
    "name" => "New Reader",
    "picture" => "https://lh3.googleusercontent.com/a/photo"
  }.freeze

  test "native GET signs in and creates the user" do
    calls = []
    validator = ->(**kwargs) { calls << kwargs; CLAIMS }

    GoogleOidcValidator.stub(:validate, validator) do
      assert_difference("User.count", 1) do
        get google_login_oidc_url, params: { id_token: "token" }
      end
    end

    assert_redirected_to root_path
    assert_nil calls.first[:nonce], "native flow must not require a nonce"
    user = User.find_by(google_uid: "google-sub-1")
    assert_equal "new.reader@example.com", user.email
    assert_equal "New Reader", user.name
    assert user.confirmed?
  end

  test "native GET with an invalid token redirects to sign in" do
    GoogleOidcValidator.stub(:validate, nil) do
      assert_no_difference("User.count") do
        get google_login_oidc_url, params: { id_token: "bad" }
      end
    end

    assert_redirected_to new_user_session_path
    assert_equal "Google sign-in failed.", flash[:alert]
  end

  test "web POST requires the session nonce" do
    GoogleOidcValidator.stub(:validate, CLAIMS) do
      post google_login_oidc_url, params: { id_token: "token" }, as: :json
    end

    assert_response :unauthorized
    assert_equal "error", response.parsed_body["status"]
  end

  test "web POST validates against the session nonce and consumes it" do
    old_client_id = ENV["GOOGLE_CLIENT_ID"]
    ENV["GOOGLE_CLIENT_ID"] = "web-client.apps.googleusercontent.com"
    begin
      get new_user_session_url
    ensure
      ENV["GOOGLE_CLIENT_ID"] = old_client_id
    end
    assert_select "[data-controller='google-signin']"
    nonce = session[:google_oidc_nonce]
    assert nonce.present?, "login page should issue a nonce"

    calls = []
    validator = ->(**kwargs) { calls << kwargs; CLAIMS }

    GoogleOidcValidator.stub(:validate, validator) do
      post google_login_oidc_url, params: { id_token: "token" }
    end

    assert_response :success
    assert_equal "ok", response.parsed_body["status"]
    assert_equal nonce, calls.first[:nonce]
    assert_nil session[:google_oidc_nonce]
    assert TelegramSignInNonce.exists?(nonce: nonce)
  end
end
