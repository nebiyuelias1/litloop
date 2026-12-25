require "test_helper"

class TelegramMiniAppLoginControllerTest < ActionDispatch::IntegrationTest
  BOT_TOKEN = "123456:test-bot-token"

  setup do
    @previous_token = ENV["TELEGRAM_BOT_TOKEN"]
    ENV["TELEGRAM_BOT_TOKEN"] = BOT_TOKEN
  end

  teardown do
    ENV["TELEGRAM_BOT_TOKEN"] = @previous_token
    AuthRateLimited.store = nil
  end

  test "signs in with fresh, signed initData" do
    get telegram_mini_app_login_path(init_data)
    assert_redirected_to root_path
    assert User.exists?(telegram_id: 4242)
  end

  test "the same initData signs in only once" do
    data = init_data
    get telegram_mini_app_login_path(data)
    assert_redirected_to root_path

    reset!
    get telegram_mini_app_login_path(data)
    assert_response :unauthorized
  end

  test "used initData is remembered for longer than it is accepted" do
    assert_operator TelegramMiniAppLoginController::MAX_AGE, :<, TelegramSignInNonce::VALIDITY_PERIOD - 1.hour
  end

  test "refuses stale initData" do
    get telegram_mini_app_login_path(init_data(auth_date: 2.days.ago.to_i))
    assert_response :unauthorized
  end

  test "refuses a wrong hash" do
    get telegram_mini_app_login_path(init_data.merge(hash: "0" * 64))
    assert_response :unauthorized
  end

  test "refuses everything without a bot token, whose key anyone could compute" do
    ENV["TELEGRAM_BOT_TOKEN"] = ""
    get telegram_mini_app_login_path(init_data(token: ""))
    assert_response :unauthorized
  end

  test "is rate limited" do
    AuthRateLimited.store = ActiveSupport::Cache::MemoryStore.new
    10.times { get telegram_mini_app_login_path(hash: "x", auth_date: Time.now.to_i) }
    get telegram_mini_app_login_path(init_data)
    assert_response :unauthorized
    assert_not User.exists?(telegram_id: 4242)
  end

  private

  def init_data(auth_date: Time.now.to_i, token: BOT_TOKEN)
    data = {
      query_id: "AAH#{SecureRandom.hex(4)}",
      user: { id: 4242, first_name: "Abebe", username: "abebe" }.to_json,
      auth_date: auth_date.to_s
    }
    check = data.map { |k, v| "#{k}=#{v}" }.sort.join("\n")
    secret = OpenSSL::HMAC.digest("sha256", "WebAppData", token)
    data.merge(hash: OpenSSL::HMAC.hexdigest("sha256", secret, check))
  end
end
