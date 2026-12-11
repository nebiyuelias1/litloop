require "test_helper"

class DeviceLinksControllerTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  setup do
    @me = users(:one)
    @pairing, = DevicePairing.start!(device_name: "Kobo Clara")
  end

  test "signing in returns to /link with the code still filled in" do
    get link_device_path(code: @pairing.formatted_user_code)
    assert_redirected_to new_user_session_path

    post user_session_path, params: { user: { email: @me.email, password: "password123" } }
    assert_redirected_to link_device_path(code: @pairing.formatted_user_code)
  end

  test "the code form is easy to type on a phone" do
    sign_in @me
    get link_device_path

    assert_response :success
    assert_select "input[name=code][autocapitalize=characters][autocomplete=one-time-code]"
  end

  test "a wrong code re-shows the form with an error" do
    sign_in @me
    post link_device_path, params: { code: "ZZZZ-ZZZZ" }

    assert_response :unprocessable_content
    assert_select "#link-code-error", text: /doesn't match/
  end

  test "the confirmation screen names the device, and the code stays out of URLs" do
    sign_in @me
    post link_device_path, params: { code: @pairing.formatted_user_code }

    assert_redirected_to confirm_link_device_path
    assert_not_includes response.location, @pairing.user_code
    follow_redirect!
    assert_select "h1", text: "Link this device?"
    assert_select "p", text: "Kobo Clara"
    assert_select "form[action=?]", approve_link_device_path
    assert_select "form[action=?]", deny_link_device_path
  end

  test "confirm, approve and deny need a code entered first" do
    sign_in @me
    get confirm_link_device_path
    assert_redirected_to link_device_path

    post approve_link_device_path
    assert_redirected_to link_device_path
    assert @pairing.reload.pending?
  end

  test "approving links the pairing to the signed-in member" do
    sign_in @me
    post link_device_path, params: { code: @pairing.user_code }
    post approve_link_device_path

    assert @pairing.reload.approved?
    assert_equal @me, @pairing.user
  end

  test "a code can't be approved twice" do
    sign_in @me
    post link_device_path, params: { code: @pairing.user_code }
    post approve_link_device_path
    post approve_link_device_path

    assert_redirected_to link_device_path
    assert_match(/expired or was already used/, flash[:alert])
  end

  test "the done page needs a fresh approval" do
    sign_in @me
    get linked_device_path
    assert_redirected_to link_device_path
  end

  test "code entry is rate limited per member" do
    AuthRateLimited.store = ActiveSupport::Cache::MemoryStore.new
    sign_in @me
    10.times { post link_device_path, params: { code: "ZZZZ-ZZZZ" } }
    post link_device_path, params: { code: @pairing.user_code }

    assert_redirected_to link_device_path
    assert_equal I18n.t("auth.rate_limited"), flash[:alert]
    assert_nil session[DeviceLinksController::SESSION_KEY]
  ensure
    AuthRateLimited.store = nil
  end

  test "code entry is rate limited per IP across accounts" do
    AuthRateLimited.store = ActiveSupport::Cache::MemoryStore.new
    members = [ users(:one), users(:two), users(:three) ]
    30.times do |i|
      sign_in members[i / 10]
      post link_device_path, params: { code: "ZZZZ-ZZZZ" }
      assert_response :unprocessable_content
    end
    sign_in User.create!(name: "Fourth", email: "fourth@example.com", password: "password123", confirmed_at: Time.current)
    post link_device_path, params: { code: "ZZZZ-ZZZZ" }

    assert_redirected_to link_device_path
    assert_equal I18n.t("auth.rate_limited"), flash[:alert]
  ensure
    AuthRateLimited.store = nil
  end
end
