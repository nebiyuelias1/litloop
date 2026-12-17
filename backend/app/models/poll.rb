class Poll < ApplicationRecord
  belongs_to :book_read

  # The option the organizer selected when finalizing; set from finalize → select_book.
  # Legacy polls finalized before this column exist get away with none.
  belongs_to :selected_poll_option, class_name: "PollOption", optional: true

  # Before the options go: polls.selected_poll_option_id points at one of them.
  before_destroy :forget_selected_option, prepend: true
  has_many :poll_options, dependent: :destroy
  has_many :poll_votes, through: :poll_options

  accepts_nested_attributes_for :poll_options, allow_destroy: true, reject_if: :all_blank

  # How the organizer settled it; see #finalize! and #draw!.
  enum :selection_method, { majority: 0, draw: 1, organizer_choice: 2 }, prefix: :picked_by

  validates :text, presence: true
  validates :end_date, presence: true
  validate :must_have_at_least_two_options

  def active?
    return false if finalized_at.present?
    end_date.nil? || end_date.future?
  end

  # The options with the most votes; none when nobody voted.
  def winning_options
    options_with_counts = poll_options.left_joins(:poll_votes).group("poll_options.id").select("poll_options.*, COUNT(poll_votes.id) AS votes_count")
    max_votes = options_with_counts.map { |o| o.votes_count }.max
    return [] unless max_votes.to_i.positive?

    options_with_counts.select { |o| o.votes_count == max_votes }
  end

  def finalized?
    finalized_at.present?
  end

  def tied?
    winning_options.size > 1
  end

  # Option id => votes.
  def vote_counts
    poll_options.left_joins(:poll_votes).group("poll_options.id").count("poll_votes.id")
  end

  # Option id => votes as they stood when the poll was finalized. Nil before
  # that, and for polls finalized before this was recorded.
  def recorded_vote_counts
    results&.transform_keys(&:to_i) if finalized?
  end

  # Picks option as the session's book. Records how (a sole leader is a
  # majority; anything else is the organizer's choice unless it came from
  # #draw!) and snapshots the votes. Returns false if already finalized. The
  # lock keeps a second request from replacing the first one's result.
  def finalize!(option, method: nil)
    with_lock do
      next false if finalized?

      leaders = winning_options
      method ||= leaders.size == 1 && leaders.first.id == option.id ? :majority : :organizer_choice
      book_read.update!(book: option.book)
      update!(finalized_at: Time.current, selected_poll_option: option, selection_method: method, results: vote_counts)
      true
    end
  end

  # Settles a tie by drawing one of the leading options at random, once: the
  # draw finalizes the poll, so reloading can't re-roll it. Returns the drawn
  # option, or nil when there's no tie or the poll is already finalized.
  def draw!
    with_lock do
      next if finalized? || !tied?

      drawn = winning_options.sample(random: SecureRandom)
      drawn if finalize!(drawn, method: :draw)
    end
  end

  private

  def forget_selected_option
    update_column(:selected_poll_option_id, nil) if selected_poll_option_id
  end

  def must_have_at_least_two_options
    if poll_options.reject(&:marked_for_destruction?).length < 2
      errors.add(:base, "must have at least two options")
    end
  end
end
