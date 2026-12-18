# On/off switches an admin can flip without a deploy. Off until turned on.
class AppSetting < ApplicationRecord
  WRAPPED_EMAILS = "wrapped_emails".freeze

  validates :key, presence: true, uniqueness: true

  def self.enabled?(key) = exists?(key: key, enabled: true)

  def self.set(key, enabled)
    find_or_initialize_by(key: key).update!(enabled: enabled)
  end
end
