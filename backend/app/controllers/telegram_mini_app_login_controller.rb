# frozen_string_literal: true

class TelegramMiniAppLoginController < ApplicationController
  include AuthRateLimited

  skip_before_action :verify_authenticity_token, only: [ :create ]
  rate_limit_auth to: 10, within: 3.minutes, with: -> { authentication_failed }

  # Telegram signs initData when the Mini App opens; an older copy (from a
  # log, browser history or a shared link) must not sign anyone in. Well
  # inside the time used hashes are kept (TelegramSignInNonce), so one can't
  # be forgotten while it's still accepted.
  MAX_AGE = 12.hours
  # The fields Telegram's initData carries, apart from the hash itself.
  INIT_DATA_KEYS = %w[query_id user receiver chat chat_type chat_instance start_param can_send_after auth_date signature].freeze

  # The layout redirects here with the Telegram initData as query parameters.
  # The request isn't logged (config/initializers/logtail.rb).
  def create
    user_data = verified_user_data
    return authentication_failed unless user_data

    user = User.from_telegram_auth(user_data)
    sign_in(user)
    redirect_to root_path, notice: "Successfully logged in."
  end

  private

  # We can't redirect to a login page, as it's inside the mini app.
  def authentication_failed
    render plain: "Authentication failed. Invalid data from Telegram.", status: :unauthorized
  end

  # The signed user, once per initData: the hash is recorded as used, so the
  # same initData can't sign in again.
  def verified_user_data
    received_hash = params[:hash].to_s
    # Without the bot token the key would be public: anyone could sign.
    return if ENV["TELEGRAM_BOT_TOKEN"].blank? || received_hash.blank? || !fresh?
    return unless ActiveSupport::SecurityUtils.secure_compare(expected_hash, received_hash)

    user_data = JSON.parse(params[:user].to_s)
    return unless user_data.is_a?(Hash) && user_data["id"].present?

    TelegramSignInNonce.consume!("telegram-mini-app:#{received_hash}")
    user_data
  rescue JSON::ParserError, TelegramSignInNonce::AlreadyUsed
    nil
  end

  def fresh?
    auth_date = Integer(params[:auth_date].to_s, exception: false)
    auth_date.present? && Time.zone.at(auth_date).between?(MAX_AGE.ago, 1.minute.from_now)
  end

  # Telegram's spec: HMAC-SHA256 of the sorted "key=value" lines, keyed with
  # HMAC-SHA256("WebAppData", bot token).
  def expected_hash
    data_check_string = params.slice(*INIT_DATA_KEYS).to_unsafe_h.map { |k, v| "#{k}=#{v}" }.sort.join("\n")
    secret_key = OpenSSL::HMAC.digest("sha256", "WebAppData", ENV["TELEGRAM_BOT_TOKEN"].to_s)
    OpenSSL::HMAC.hexdigest("sha256", secret_key, data_check_string)
  end
end
