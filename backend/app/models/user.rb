class User < ApplicationRecord
  # Include default devise modules. Others available are:
  # :confirmable, :lockable, :timeoutable, :trackable and :omniauthable
  devise :database_authenticatable, :registerable,
    :recoverable, :rememberable, :validatable, :confirmable

  # Deleting an account first hands its clubs and hosted reads to other
  # members (prepend: before the dependent rows below are destroyed, since the
  # successors are picked from the club's memberships).
  before_destroy :hand_over_clubs_and_reads, prepend: true

  has_many :ratings, dependent: :destroy
  has_many :reviews, dependent: :destroy
  has_many :review_likes, dependent: :destroy
  has_many :owned_book_clubs, class_name: "BookClub", foreign_key: "owner_id", inverse_of: :owner
  has_many :hosted_book_reads, class_name: "BookRead", foreign_key: "host_id", inverse_of: :host
  has_many :book_read_rsvps, dependent: :destroy
  has_many :rsvp_book_reads, through: :book_read_rsvps, source: :book_read
  has_many :book_club_members, dependent: :destroy
  has_many :membership_requests, dependent: :destroy
  has_many :poll_votes, dependent: :destroy
  # Shared club content outlives its author.
  has_many :discussion_questions, dependent: :nullify
  has_many :suggested_poll_options, class_name: "PollOption", foreign_key: "suggested_by_id", dependent: :nullify

  AVATAR_SIZE = 256
  LARGE_PHOTO_SIZE = 1600

  # The member's own profile photo. Takes precedence over avatar_url, the
  # picture a sign-in provider reported. The whole photo is kept; the avatar
  # shows the square framed in Settings (photo_crop), or else the centre.
  has_one_attached :photo do |attachable|
    attachable.variant :avatar, resize_to_fill: [ AVATAR_SIZE, AVATAR_SIZE ],
      preprocessed: ->(user) { user.photo_crop.blank? }
    # All of it, for the profile's photo viewer and the crop editor.
    attachable.variant :large, resize_to_limit: [ LARGE_PHOTO_SIZE, LARGE_PHOTO_SIZE ], preprocessed: true
  end

  MAX_PHOTO_SIZE = 5.megabytes
  ALLOWED_PHOTO_TYPES = %w[image/jpeg image/png image/webp image/gif].freeze

  # Telegram and LINE accounts get a stand-in address nobody can receive mail at.
  PLACEHOLDER_EMAIL_DOMAINS = { "telegram.com" => :telegram, "line.com" => :line }.freeze

  BIO_MAX_LENGTH = 200

  before_validation :normalize_name, :normalize_bio
  before_validation :reframe_new_photo
  before_save :track_password_choice, if: :will_save_change_to_encrypted_password?
  # New accounts keep the language they signed up in (see ApplicationController#set_locale).
  before_validation :default_locale, on: :create

  validates :name, presence: true
  validates :bio, length: { maximum: BIO_MAX_LENGTH }
  validates :locale, inclusion: { in: ->(_) { I18n.available_locales.map(&:to_s) } }, allow_nil: true
  validate :acceptable_photo

  def self.from_telegram_auth(auth)
    user = where(telegram_id: auth["id"]).first_or_initialize do |u|
      u.assign_random_password
      # TODO: Find ways of getting email address
      u.email = "#{auth["id"]}@telegram.com"
      u.skip_confirmation!
    end
    # The member may have renamed themselves or changed their photo since;
    # the provider only fills them in for a new account.
    user.name = [ auth["first_name"], auth["last_name"] ].join(" ").strip if user.new_record? || user.name.blank?
    user.username = auth["username"]
    user.avatar_url = auth["photo_url"] if user.new_record? && auth["photo_url"].present?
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
      u.assign_random_password
      # TODO: Find ways of getting email address
      u.email = "#{telegram_id}@telegram.com"
      u.skip_confirmation!
    end
    # Only for a new account, as in from_telegram_auth.
    user.name = [ given_name, family_name ].join(" ").strip if user.new_record? || user.name.blank?
    user.username = claims["preferred_username"]
    user.avatar_url = claims["picture"] if user.new_record? && claims["picture"].present?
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
      user.assign_random_password
      user.skip_confirmation!
    end

    # The Google photo only when Google is first linked: later sign-ins leave
    # the picture alone, so one the member removed in Settings stays removed.
    first_link = user.google_uid.blank?
    user.google_uid = google_uid
    user.name = claims["name"].presence || email.split("@").first if user.name.blank?
    user.avatar_url = claims["picture"] if first_link && user.avatar_url.blank? && claims["picture"].present?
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
      u.assign_random_password
      u.email = "#{auth["userId"]}@line.com"
      u.skip_confirmation!
    end
    # Only for a new account, as in from_telegram_auth.
    user.name = auth["displayName"] if user.new_record? || user.name.blank?
    user.username = auth["displayName"]
    user.avatar_url = auth["pictureUrl"] if user.new_record? && auth["pictureUrl"].present?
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

  # :telegram or :line when the account's email is a stand-in, else nil.
  def placeholder_email_provider
    PLACEHOLDER_EMAIL_DOMAINS[email.to_s.split("@", 2).last.to_s.downcase]
  end

  # A password nobody knows, for accounts made by Google, Telegram or LINE sign-in.
  def assign_random_password
    self.password = Devise.friendly_token[0, 20]
    @random_password = true
  end

  # Whether the member chose a password (signed up with one, reset or changed
  # it). Settings asks for the current password only then.
  def password_set?
    password_set_at.present?
  end

  # Whether the member can receive mail at their address, so can sign in
  # with (or reset) a password.
  def real_email?
    email.present? && placeholder_email_provider.nil?
  end

  # Whether a picture shows instead of the drawn reader.
  def picture?
    photo.attached? || avatar_url.present?
  end

  # The provider's picture at a size to view on its own. Google reports a
  # 96px one ("...=s96-c") but serves any size from the same address; the
  # other providers' pictures are shown as they come.
  def large_avatar_url
    return if avatar_url.blank?

    host = begin
      URI.parse(avatar_url).host.to_s
    rescue URI::InvalidURIError
      ""
    end
    return avatar_url unless host.end_with?(".googleusercontent.com")

    avatar_url.sub(/=s\d+(-c)?\z/, "=s#{LARGE_PHOTO_SIZE}")
  end

  # Drops the uploaded photo and the provider's picture, back to the drawn reader.
  def remove_picture!
    photo.purge_later if photo.attached?
    update_columns(avatar_url: nil, photo_crop: nil) if avatar_url.present? || photo_crop.present?
  end

  # The square framed in the Settings crop editor, as fractions of the photo's
  # width and height: "x" and "y" for its top-left corner, "width" and
  # "height" for its size. A frame reaching past the photo is pulled back
  # inside; anything else unusable is dropped, leaving the centre.
  def photo_crop=(value)
    @photo_crop_assigned = true
    super(PhotoCrop.normalize(value))
  end

  # The photo as an avatar: the framed square, else the centre (also while the
  # photo's size isn't known, as the frame is cut in pixels).
  def avatar_photo
    area = photo_crop_area
    area ? photo.variant(crop: area, resize_to_fill: [ AVATAR_SIZE, AVATAR_SIZE ]) : photo.variant(:avatar)
  end

  # photo_crop in the photo's pixels: [left, top, side, side].
  def photo_crop_area
    return unless photo_crop.present? && photo.attached?

    PhotoCrop.pixels(photo_crop, *photo.blob.metadata.values_at("width", "height"))
  end

  # Reads a new photo's size now, rather than in the background job, so the
  # framed avatar shows from the first page after saving.
  def measure_photo
    photo.blob.analyze if photo.attached? && !photo.blob.analyzed?
  end

  private

  # A new photo comes with its own frame from the crop editor; one uploaded
  # without (no JavaScript) shows its centre, not the last photo's frame.
  def reframe_new_photo
    self.photo_crop = nil if attachment_changes["photo"] && !@photo_crop_assigned
    @photo_crop_assigned = false
  end

  def acceptable_photo
    return unless photo.attached? && attachment_changes["photo"]

    if ALLOWED_PHOTO_TYPES.exclude?(photo.content_type)
      errors.add(:photo, :invalid_type)
    elsif photo.blob.byte_size > MAX_PHOTO_SIZE
      errors.add(:photo, :too_large)
    end
  end

  # Clubs pass to an admin, else the longest-standing member; reads this member
  # hosted pass to their club's owner. A club with nobody left goes with them.
  def hand_over_clubs_and_reads
    owned_book_clubs.each do |club|
      successor = club.book_club_members.where.not(user_id: id).order(role: :desc, created_at: :asc, id: :asc).first
      if successor
        # Skips club validations: an older club may not satisfy today's rules.
        club.update_column(:owner_id, successor.user_id)
        successor.admin! unless successor.admin?
      else
        self.class.connection.exec_update("UPDATE otari_usages SET book_club_id = NULL WHERE book_club_id = #{club.id.to_i}") if otari_usages_table?
        club.destroy!
      end
    end

    hosted_book_reads.includes(:book_club).find_each do |read|
      club = read.book_club
      host_id = club.owner_id if club.owner_id.present? && club.owner_id != id
      host_id ||= club.book_club_members.where.not(user_id: id).order(role: :desc, created_at: :asc, id: :asc).pick(:user_id)
      host_id ? read.update_column(:host_id, host_id) : read.destroy!
    end

    # Usage records are kept for accounting, without the member.
    self.class.connection.exec_update("UPDATE otari_usages SET user_id = NULL WHERE user_id = #{id.to_i}") if otari_usages_table?
  end

  # otari_usages arrives with the Otari feature's migration; until then there's
  # nothing to detach.
  def otari_usages_table?
    self.class.connection.data_source_exists?("otari_usages")
  end

  def normalize_name
    self.name = name.to_s.strip.presence
  end

  # A password set by assign_random_password isn't one the member knows.
  def track_password_choice
    self.password_set_at = (Time.current unless @random_password)
    @random_password = false
  end

  def default_locale
    self.locale ||= I18n.locale.to_s
  end

  # Windows line endings to \n (so they count once, as the field's counter
  # does), trailing spaces off, at most one blank line in a row.
  def normalize_bio
    self.bio = bio.to_s.gsub("\r\n", "\n").gsub(/[ \t]+$/, "").gsub(/\n{3,}/, "\n\n").strip.presence
  end
end
