class User < ApplicationRecord
  # Include default devise modules. Others available are:
  # :confirmable, :lockable, :timeoutable, :trackable and :omniauthable
  devise :database_authenticatable, :registerable,
    :recoverable, :rememberable, :validatable, :confirmable

  has_many :ratings, dependent: :destroy
  has_many :reviews, dependent: :destroy
  has_many :review_likes, dependent: :destroy
  has_many :owned_book_clubs, class_name: "BookClub", foreign_key: "owner_id", dependent: :nullify
  has_many :book_read_rsvps, dependent: :destroy
  has_many :rsvp_book_reads, through: :book_read_rsvps, source: :book_read

  before_validation :normalize_name

  validates :name, presence: true

  def self.from_telegram_auth(auth)
    user = where(telegram_id: auth["id"]).first_or_initialize do |u|
      u.password = Devise.friendly_token[0, 20]
      # TODO: Find ways of getting email address
      u.email = "#{auth["id"]}@telegram.com"
      u.skip_confirmation!
    end
    user.name = [ auth["first_name"], auth["last_name"] ].join(" ").strip
    user.username = auth["username"]
    user.avatar_url = auth["photo_url"] if auth["photo_url"].present?
    user.telegram_id = auth["id"]
    user.save!
    user
  end

  # Sign-up/login via Telegram Login (OIDC id_token claims). Matches existing
  # users on telegram_id, the same id the legacy widget reported.
  def self.from_oidc(claims)
    telegram_id = claims["id"] || claims["sub"]
    given_name = claims["given_name"] || claims["name"].to_s.split(" ").first.to_s
    family_name = claims["family_name"] || claims["name"].to_s.split(" ").drop(1).join(" ")
    user = where(telegram_id: telegram_id).first_or_initialize do |u|
      u.password = Devise.friendly_token[0, 20]
      # TODO: Find ways of getting email address
      u.email = "#{telegram_id}@telegram.com"
      u.skip_confirmation!
    end
    user.name = [ given_name, family_name ].join(" ").strip
    user.username = claims["preferred_username"]
    user.avatar_url = claims["picture"] if claims["picture"].present?
    user.telegram_id = telegram_id
    user.save!
    user
  end

  # Raised when a Google sign-in matches an existing account by email but
  # cannot safely be linked to it; the person should sign in with a password.
  class GoogleAccountConflict < StandardError; end

  # Sign-up/login via Google Sign-In (validated OIDC id_token claims, with a
  # verified email). Matches on google_uid first, then links the account that
  # owns the same email address when Google is authoritative for it.
  def self.from_google_auth(claims)
    google_uid = claims["sub"].to_s
    email = claims["email"].to_s.downcase

    user = find_by(google_uid: google_uid)
    unless user
      user = find_by(email: email)
      # Never re-point an account already linked to another Google account,
      # and only trust the email match when Google owns the address.
      if user && (user.google_uid.present? || !google_email_authoritative?(claims))
        raise GoogleAccountConflict
      end
      user ||= new(email: email)
    end

    # New users get a random password. For an existing unconfirmed account,
    # Google has verified the address but whoever registered it here never did:
    # resetting the password stops a pre-registered account from hijacking the
    # Google user's sign-in.
    if user.new_record? || !user.confirmed?
      user.password = Devise.friendly_token[0, 20]
      user.skip_confirmation!
    end

    user.google_uid = google_uid
    user.name = claims["name"].presence || email.split("@").first if user.name.blank?
    user.avatar_url = claims["picture"] if user.avatar_url.blank? && claims["picture"].present?
    user.save!
    user
  end

  # Google vouches for current ownership of an address only for Gmail and for
  # Google Workspace accounts (which carry an `hd` claim); other addresses were
  # verified once, when the Google account was created, and may since have
  # changed hands.
  def self.google_email_authoritative?(claims)
    claims["email"].to_s.downcase.end_with?("@gmail.com") || claims["hd"].present?
  end

  def self.from_line_auth(auth)
    user = where(line_id: auth["userId"]).first_or_initialize do |u|
      u.password = Devise.friendly_token[0, 20]
      u.email = "#{auth["userId"]}@line.com"
      u.skip_confirmation!
    end
    user.name = auth["displayName"]
    user.username = auth["displayName"]
    user.avatar_url = auth["pictureUrl"] if auth["pictureUrl"].present?
    user.line_id = auth["userId"]
    user.save!
    user
  end

  def to_s
    name.presence || username.presence || anonymized_email || "Unknown"
  end

  def anonymized_email
    return nil if email.blank?
    user_part, domain_part = email.split("@")
    return email if domain_part.blank?

    if user_part.length <= 1
      "*@#{domain_part}"
    elsif user_part.length == 2
      "#{user_part[0]}*@#{domain_part}"
    else
      "#{user_part[0]}***#{user_part[-1]}@#{domain_part}"
    end
  end

  def name_initial
    (name.presence || username.presence || "U").strip.first.upcase
  end

  def default_avatar_svg
    ReaderAvatar.for(self).to_svg
  end

  private

  def normalize_name
    self.name = name.to_s.strip.presence
  end
end
