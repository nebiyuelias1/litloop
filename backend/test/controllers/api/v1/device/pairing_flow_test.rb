require "test_helper"

# The whole device flow: the e-reader starts pairing and polls, the member
# approves at /link on their phone.
class Api::V1::Device::PairingFlowTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers
  include ActiveSupport::Testing::TimeHelpers

  setup { @me = users(:one) }

  def start_pairing(name = "Kobo Libra 2")
    post api_v1_device_pairings_path, params: { device_name: name }, as: :json
    assert_response :success
    response.parsed_body
  end

  def poll(device_code)
    post api_v1_device_token_path, params: { device_code: device_code }, as: :json
    response.parsed_body
  end

  test "start pairing returns the codes, where to enter them, and how often to poll" do
    body = start_pairing

    assert_match(/\A[A-HJKMNP-Z2-9]{4}-[A-HJKMNP-Z2-9]{4}\z/, body["user_code"])
    assert body["device_code"].present?
    assert_equal link_device_url, body["verification_url"]
    assert_equal link_device_url(code: body["user_code"]), body["verification_url_complete"]
    assert_equal 600, body["expires_in"]
    assert_equal 5, body["interval"]
    assert_equal "no-store", response.headers["Cache-Control"]
    assert_equal "Kobo Libra 2", DevicePairing.last.device_name
  end

  test "full lifecycle: pending, slow_down, approve at /link, token once" do
    body = start_pairing

    travel_to Time.current do
      assert_equal "authorization_pending", poll(body["device_code"])["error"]
      assert_response :bad_request
      assert_equal "slow_down", poll(body["device_code"])["error"]
      assert_response :bad_request
    end

    sign_in @me
    get link_device_path(code: body["user_code"])
    assert_select "input[name=code][value=?]", body["user_code"]
    post link_device_path, params: { code: body["user_code"].downcase.delete("-") }
    assert_redirected_to confirm_link_device_path
    follow_redirect!
    assert_select "p", text: "Kobo Libra 2"
    post approve_link_device_path
    assert_redirected_to linked_device_path
    follow_redirect!
    assert_select "p", text: /Kobo Libra 2 will finish linking/

    travel 6.seconds do
      token = poll(body["device_code"])
      assert_response :success
      assert_equal "Bearer", token["token_type"]
      assert_equal @me, ApiToken.authenticate(token["access_token"]).user
      assert_equal "Kobo Libra 2", @me.api_tokens.last.name
    end

    travel 12.seconds do
      assert_no_difference -> { ApiToken.count } do
        assert_equal "invalid_grant", poll(body["device_code"])["error"]
      end
      assert_response :bad_request
    end
  end

  test "denied pairings answer access_denied" do
    body = start_pairing
    sign_in @me
    post link_device_path, params: { code: body["user_code"] }
    post deny_link_device_path

    assert_redirected_to link_device_path
    assert_equal "Kobo Libra 2 was not linked.", flash[:notice]
    assert_equal "access_denied", poll(body["device_code"])["error"]
    assert_equal 0, ApiToken.count
  end

  test "expired pairings answer expired_token and can't be approved" do
    body = start_pairing
    sign_in @me
    post link_device_path, params: { code: body["user_code"] }

    travel 11.minutes do
      post approve_link_device_path
      assert_redirected_to link_device_path
      assert_match(/expired/, flash[:alert])
      assert_equal "expired_token", poll(body["device_code"])["error"]
    end
  end

  test "unknown or missing device codes" do
    assert_equal "invalid_grant", poll("not-a-real-code")["error"]
    assert_response :bad_request

    post api_v1_device_token_path, params: {}, as: :json
    assert_response :bad_request
    assert_equal "invalid_request", response.parsed_body["error"]
  end

  test "malformed JSON gets a JSON error" do
    post api_v1_device_token_path, params: "{not json", headers: { "Content-Type" => "application/json" }
    assert_response :bad_request
    assert_equal "invalid_json", response.parsed_body["error"]
  end

  test "starting pairings is rate limited per IP" do
    AuthRateLimited.store = ActiveSupport::Cache::MemoryStore.new
    10.times { start_pairing }
    post api_v1_device_pairings_path, params: { device_name: "Kobo" }, as: :json

    assert_response :too_many_requests
    assert_equal "rate_limited", response.parsed_body["error"]
  ensure
    AuthRateLimited.store = nil
  end

  test "polling is rate limited per IP" do
    AuthRateLimited.store = ActiveSupport::Cache::MemoryStore.new
    60.times { poll("x") }
    poll("x")

    assert_response :too_many_requests
  ensure
    AuthRateLimited.store = nil
  end
end
