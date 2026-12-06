# frozen_string_literal: true

# What a finalized poll decided and what almost won: the picked option, the
# runner-ups, the margin, and how it was settled. Polls finalized since
# selection_method was recorded say so; for older ones it's inferred from
# their votes.
class PollOutcome
  Entry = Struct.new(:option, :votes, keyword_init: true) do
    def label = option.book&.title.presence || option.content
    def book = option.book
  end

  attr_reader :poll

  def initialize(poll)
    @poll = poll
  end

  def finalized? = poll.finalized?

  # All options, most votes first.
  def ranking
    @ranking ||= begin
      counts = recorded_counts || live_counts
      poll.poll_options.map { |option| Entry.new(option: option, votes: counts[option.id].to_i) }
        .sort_by { |entry| [ -entry.votes, entry.option.id ] }
    end
  end

  def picked
    @picked ||= begin
      option = poll.selected_poll_option ||
        (book_id = poll.book_read&.book_id) && poll.poll_options.find { |o| o.book_id == book_id }
      option && ranking.find { |entry| entry.option.id == option.id }
    end
  end

  def leaders
    top = ranking.first&.votes
    ranking.select { |entry| entry.votes == top }
  end

  def tie?
    leaders.size > 1
  end

  # :majority, :draw, :organizer_choice, or for older polls :tie (we can't
  # know how the tie was broken). Nil until finalized with a known pick.
  def settled_by
    return unless finalized? && picked
    return poll.selection_method.to_sym if poll.selection_method

    if leaders.include?(picked)
      tie? ? :tie : :majority
    else
      :organizer_choice
    end
  end

  # The options with the most votes after the picked one (several if tied).
  def runner_ups
    return [] unless picked

    rivals = ranking - [ picked ]
    best = rivals.first&.votes
    best.nil? ? [] : rivals.select { |entry| entry.votes == best }
  end

  # Votes between the pick and the runner-up; 0 for a tie, negative when the
  # organizer picked a book that got fewer votes.
  def margin
    return unless picked && runner_ups.any?

    picked.votes - runner_ups.first.votes
  end

  # A runner-up that lost a draw, tied, or fell short by one vote.
  def near_miss?
    margin.present? && margin.between?(0, 1) && runner_ups.first.votes.positive?
  end

  def total_votes
    ranking.sum(&:votes)
  end

  private

  def recorded_counts
    poll.results&.transform_keys(&:to_i)
  end

  def live_counts
    poll.vote_counts
  end
end
