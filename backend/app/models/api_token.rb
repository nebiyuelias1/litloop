# A long-lived credential for a device (a Kobo running KOReader) that syncs
# reading progress. Created by the device pairing flow (DevicePairing); the
# member sees and revokes them under Settings → Linked devices.
#
# The raw token is shown to the device once and never stored or logged; the
# table holds its HMAC (see SecretDigest).
class ApiToken < ApplicationRecord
  PREFIX = "lit_".freeze
  SCOPES = %w[reading_sync].freeze
  NAME_MAX_LENGTH = 60
  LAST_USED_PRECISION = 1.hour

  belongs_to :user
  has_many :reading_events, dependent: :nullify

  validates :name, presence: true, length: { maximum: NAME_MAX_LENGTH }
  validates :scope, inclusion: { in: SCOPES }
  validates :token_digest, presence: true, uniqueness: true

  scope :active, -> { where(revoked_at: nil) }

  # Returns [record, raw_token]. The raw token can't be recovered later.
  def self.generate!(user:, name:, scope: "reading_sync")
    raw = PREFIX + SecureRandom.base58(32)
    record = create!(user: user, name: name.to_s.squish.truncate(NAME_MAX_LENGTH, omission: "").presence || "KOReader",
      scope: scope, token_digest: SecretDigest.digest(raw))
    [ record, raw ]
  end

  # The active token for a raw value, or nil.
  def self.authenticate(raw)
    return unless raw.is_a?(String) && raw.start_with?(PREFIX) && raw.length <= 100

    active.includes(:user).find_by(token_digest: SecretDigest.digest(raw))
  end

  def revoke!
    update!(revoked_at: Time.current) unless revoked?
  end

  def revoked?
    revoked_at.present?
  end

  # At most one write an hour, so every sync doesn't write a row.
  def touch_last_used!(now = Time.current)
    return if last_used_at && last_used_at > now - LAST_USED_PRECISION

    update_column(:last_used_at, now)
  end
end
