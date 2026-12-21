class BookRead < ApplicationRecord
  belongs_to :book, optional: true
  belongs_to :book_club
  belongs_to :host, class_name: "User"

  has_one :poll, dependent: :destroy
  has_one :book_swap, dependent: :destroy
  has_many :discussion_questions, dependent: :destroy
  has_many :book_read_rsvps, dependent: :destroy
  has_many :rsvp_users, through: :book_read_rsvps, source: :user

  accepts_nested_attributes_for :poll, reject_if: :all_blank
  accepts_nested_attributes_for :book_swap, reject_if: :all_blank

  validates :meetup_time, presence: true
  # Optional: a host can schedule a read before the venue is decided.
  # Google place IDs are URL-safe base64-like strings.
  validates :meetup_place_id, length: { maximum: 255 }, format: { with: /\A[\w-]+\z/ }, allow_blank: true
  validates :meetup_address, length: { maximum: 500 }

  before_validation :normalize_meetup_place
  validates :max_capacity, numericality: { only_integer: true, greater_than_or_equal_to: 2 }, allow_nil: true
  validates :host, presence: true

  validate :has_exactly_one_selection
  validate :meetup_time_cannot_be_in_the_past, if: :will_save_change_to_meetup_time?

  def swap?
    book_swap.present? && !book_swap.marked_for_destruction?
  end

  # "book", "poll" or "swap". Chosen when the session is scheduled and fixed after that.
  def selection_type
    if swap?
      "swap"
    elsif poll.present?
      "poll"
    else
      "book"
    end
  end

  # Headline for the session: the chosen book, the poll question, or the swap's name.
  def display_title(fallback = I18n.t("new_reading_session"))
    book&.title.presence || poll&.text.presence || book_swap&.title.presence || fallback
  end

  # One-line summary under a swap's title: the host's guidelines, else the generic tagline.
  def swap_summary
    book_swap&.guidelines.to_s.squish.presence || I18n.t("swap_subtitle")
  end

  # "Name, address" when a place was picked from search, else just what the host typed.
  def meetup_location_with_address
    [ meetup_location, meetup_address ].compact_blank.uniq.join(", ").presence
  end

  # Placeholders hosts type while the venue isn't decided yet.
  TBD_LOCATION_PATTERN = /\A\s*(tbd|tba|tbc|to be (decided|determined|announced|confirmed))\W*\z/i

  # True when there's no real place to point people to: left empty, or a
  # placeholder like "TBD" typed by hand (a place picked from search is real).
  def meetup_location_tbd?
    return false if meetup_place_id.present?

    meetup_location.blank? || TBD_LOCATION_PATTERN.match?(meetup_location)
  end

  # For emails: the location, or "TBD" until the host sets one.
  def meetup_location_label
    meetup_location_with_address || I18n.t("tbd")
  end

  # Opens the meetup spot in Google Maps (the app when installed, else the website).
  # With a place ID it opens the exact place; without one it searches the typed text.
  def meetup_map_url
    return if meetup_location_tbd?

    query = meetup_location_with_address

    params = { api: 1, query: query }
    params[:query_place_id] = meetup_place_id if meetup_place_id.present?
    "https://www.google.com/maps/search/?#{params.to_query}"
  end

  def can_post_discussion_question?(user)
    return false if user.blank? || swap?

    rsvp_users.exists?(id: user.id)
  end

  def full?
    max_capacity.present? && book_read_rsvps.going.count >= max_capacity
  end

  def visible_discussion_questions_for(user)
    questions = discussion_questions.includes(:question_translations)
    if user&.admin? || book_club.owner == user || book_club.book_club_members.exists?(user: user, role: :admin)
      questions.order(:position)
    else
      visible = questions.revealed
      visible = visible.or(questions.where(user: user)) if user
      visible.order(:position)
    end
  end

  CALENDAR_UPDATE_TRIGGER_ATTRIBUTES = %w[meetup_location meetup_address meetup_time].freeze

  before_save :increment_calendar_sequence, if: :schedule_changed?
  after_commit :queue_schedule_update_invite, on: :update, if: :saved_change_to_schedule?

  private

  # The address and place ID describe the picked place, so they go together:
  # an address without a place ID is stale (the host retyped the location).
  def normalize_meetup_place
    # A new location without a new pick (admin dashboard, the plain-text form,
    # or the search field without JavaScript) is no longer the picked place.
    self.meetup_place_id = nil if meetup_location_changed? && !meetup_place_id_changed?
    self.meetup_place_id = meetup_place_id.to_s.strip.presence
    self.meetup_address = meetup_place_id ? meetup_address.to_s.squish.presence : nil
  end

  def schedule_changed?
    persisted? && CALENDAR_UPDATE_TRIGGER_ATTRIBUTES.any? { |attr| attribute_changed?(attr) }
  end

  def saved_change_to_schedule?
    CALENDAR_UPDATE_TRIGGER_ATTRIBUTES.any? { |attr| saved_change_to_attribute?(attr) }
  end

  def increment_calendar_sequence
    latest_seq = self.class.where(id: id).lock.pick(:calendar_sequence) || calendar_sequence || 0
    self.calendar_sequence = latest_seq + 1
  end

  def queue_schedule_update_invite
    delay = ENV.fetch("BOOK_READ_UPDATE_DEBOUNCE_MINUTES", 10).to_i.minutes
    SendBookReadInviteJob.set(wait: delay).perform_later(id, calendar_sequence)
  end

  # A session is either a fixed book, a poll to pick one, or a book swap.
  # A poll keeps its record once it picks a book, so book + poll is allowed.
  def has_exactly_one_selection
    has_poll = poll.present? && !poll.marked_for_destruction?
    # book covers an assigned but unsaved Book, which has no book_id yet
    has_book = book_id.present? || book.present?

    if swap?
      errors.add(:base, "A book swap can't also have a book or a poll") if has_book || has_poll
    elsif !has_book && !has_poll
      errors.add(:base, "You must select a specific book, create a poll, or set up a book swap for this session")
    end
  end

  def meetup_time_cannot_be_in_the_past
    if meetup_time.present? && meetup_time < Time.current
      errors.add(:meetup_time, "cannot be in the past")
    end
  end
end
