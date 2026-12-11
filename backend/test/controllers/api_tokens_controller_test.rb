require "test_helper"

class ApiTokensControllerTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  setup do
    @me = users(:one)
    @token, @raw = ApiToken.generate!(user: @me, name: "Kobo Libra 2")
  end

  test "settings list linked devices with an Unlink button" do
    @token.update_column(:last_used_at, 2.hours.ago)
    ApiToken.generate!(user: @me, name: "Old Kobo").first.revoke!
    sign_in @me
    get edit_user_registration_path

    assert_response :success
    assert_select "#settings-devices li", count: 1
    assert_select "#settings-devices", text: /Kobo Libra 2/
    assert_select "#settings-devices", text: /last synced about 2 hours ago/
    assert_select "#settings-devices form[action=?]", api_token_path(@token)
    assert_not_includes response.body, "Old Kobo"
  end

  test "settings say when nothing is linked" do
    sign_in users(:two)
    get edit_user_registration_path

    assert_select "#settings-devices", text: /No devices linked yet/
  end

  test "unlinking revokes the token" do
    sign_in @me
    delete api_token_path(@token)

    assert_redirected_to edit_user_registration_path(anchor: "settings-devices")
    assert @token.reload.revoked?
    assert_nil ApiToken.authenticate(@raw)
  end

  test "members can't unlink someone else's device" do
    sign_in users(:two)
    delete api_token_path(@token)

    assert_not @token.reload.revoked?
  end

  test "signed-out visitors are sent to sign in" do
    delete api_token_path(@token)

    assert_redirected_to new_user_session_path
    assert_not @token.reload.revoked?
  end

  test "a device token does not sign anyone in to account pages" do
    get edit_user_registration_path, headers: { "Authorization" => "Bearer #{@raw}" }
    assert_redirected_to new_user_session_path

    delete api_token_path(@token), headers: { "Authorization" => "Bearer #{@raw}" }
    assert_redirected_to new_user_session_path
    assert_not @token.reload.revoked?
  end
end
