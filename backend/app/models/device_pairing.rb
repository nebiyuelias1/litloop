# Links an e-reader to an account without typing a password on it, after
# the OAuth 2.0 Device Authorization Grant (RFC 8628):
#
# 1. The device starts a pairing (.start!) and shows the short user_code.
# 2. On their phone the member opens /link, signs in, enters the code and
#    approves (or denies) the device.
# 3. Meanwhile the device polls with its secret device_code (#poll!); once
#    approved it gets an ApiToken, exactly once.
#
# Only a digest of the device_code is stored (SecretDigest). Expired rows are
# pruned when new pairings start.
class DevicePairing < ApplicationRecord
  LIFETIME = 10.minutes
  POLL_INTERVAL = 5 # seconds, sent to the device as `interval`
  # Network jitter: a poll this much early still counts as on time.
  POLL_TOLERANCE = 1.second
  # Kept a while past expiry so late polls hear expired_token, not invalid_grant.
  PRUNE_AFTER = 1.hour
  # No 0/O, 1/I/L: easy to read off an e-ink screen and type on a phone.
  USER_CODE_ALPHABET = "ABCDEFGHJKMNPQRSTUVWXYZ23456789".chars.freeze
  USER_CODE_LENGTH = 8
  DEVICE_NAME_MAX_LENGTH = ApiToken::NAME_MAX_LENGTH
  DEFAULT_DEVICE_NAME = "KOReader".freeze

  belongs_to :user, optional: true

  enum :status, { pending: 0, approved: 1, denied: 2, consumed: 3 }

  validates :device_code_digest, :user_code, :device_name, :expires_at, presence: true

  scope :unexpired, ->(now = Time.current) { where(expires_at: now..) }

  # Returns [pairing, raw_device_code].
  def self.start!(device_name:, now: Time.current)
    prune!(now)
    raw_device_code = SecureRandom.urlsafe_base64(32)
    attempts = 0
    begin
      pairing = create!(device_code_digest: SecretDigest.digest(raw_device_code), user_code: generate_user_code,
        device_name: clean_device_name(device_name), expires_at: now + LIFETIME)
    rescue ActiveRecord::RecordNotUnique
      # Another pending pairing drew the same user code (1 in 31^8).
      retry if (attempts += 1) < 5
      raise
    end
    [ pairing, raw_device_code ]
  end

  def self.prune!(now = Time.current)
    where(expires_at: ...(now - PRUNE_AFTER)).delete_all
  end

  def self.generate_user_code
    Array.new(USER_CODE_LENGTH) { USER_CODE_ALPHABET[SecureRandom.random_number(USER_CODE_ALPHABET.size)] }.join
  end

  # "abcd-efgh", "ABCD EFGH" and "abcdefgh" all read as ABCDEFGH.
  def self.normalize_user_code(input)
    input.to_s.upcase.gsub(/[^A-Z0-9]/, "")
  end

  def self.find_pending_by_user_code(input, now: Time.current)
    code = normalize_user_code(input)
    return unless code.length == USER_CODE_LENGTH

    pending.unexpired(now).find_by(user_code: code)
  end

  def self.find_by_device_code(raw)
    return unless raw.is_a?(String) && raw.present? && raw.length <= 100

    find_by(device_code_digest: SecretDigest.digest(raw))
  end

  def self.clean_device_name(name)
    name.to_s.squish.truncate(DEVICE_NAME_MAX_LENGTH, omission: "").presence || DEFAULT_DEVICE_NAME
  end

  # ABCD-EFGH
  def formatted_user_code
    user_code.scan(/.{1,4}/).join("-")
  end

  def expired?(now = Time.current)
    expires_at <= now
  end

  # Both are conditional updates, so a pairing is decided once even if the
  # member taps twice or the code expires meanwhile. True if this call decided.
  def approve!(user, now: Time.current)
    decide!(status: :approved, user_id: user.id, now: now)
  end

  def deny!(user, now: Time.current)
    decide!(status: :denied, user_id: user.id, now: now)
  end

  # The device's poll. Returns [:issued, raw_token] once, after approval;
  # otherwise [error] with RFC 8628's error codes.
  def poll!(now: Time.current)
    return [ :access_denied ] if denied?
    return [ :invalid_grant ] if consumed?
    return [ :expired_token ] if expired?(now)

    too_soon = last_polled_at && last_polled_at > now - (POLL_INTERVAL.seconds - POLL_TOLERANCE)
    update_column(:last_polled_at, now)
    return [ :slow_down ] if too_soon
    return [ :authorization_pending ] if pending?

    issue_token!(now)
  end

  private

  def decide!(status:, user_id:, now:)
    decided = self.class.pending.unexpired(now).where(id: id)
      .update_all(status: self.class.statuses[status], user_id: user_id, updated_at: now) == 1
    reload
    decided
  end

  def issue_token!(now)
    transaction do
      # Whoever flips approved → consumed issues the token; a concurrent poll can't.
      claimed = self.class.approved.where(id: id).update_all(status: self.class.statuses[:consumed], updated_at: now) == 1
      next [ :invalid_grant ] unless claimed

      _token, raw = ApiToken.generate!(user: user, name: device_name)
      reload
      [ :issued, raw ]
    end
  end
end
