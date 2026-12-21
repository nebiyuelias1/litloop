require "test_helper"

class PollOutcomeTest < ActiveSupport::TestCase
  setup do
    @poll = polls(:one)
    @one = poll_options(:one)
    @two = poll_options(:two)
    @third = @poll.poll_options.create!(content: "Third option")
  end

  test "a majority win with a runner-up one vote behind is a near miss" do
    vote(@one, users(:three))
    @poll.finalize!(@one)

    outcome = PollOutcome.new(@poll.reload)
    assert_equal :majority, outcome.settled_by
    assert_equal @one, outcome.picked.option
    assert_equal [ @two ], outcome.runner_ups.map(&:option)
    assert_equal 1, outcome.margin
    assert outcome.near_miss?
    assert_equal 3, outcome.total_votes
  end

  test "a draw's runner-ups are the options it beat" do
    drawn = @poll.draw!
    outcome = PollOutcome.new(@poll.reload)

    assert_equal :draw, outcome.settled_by
    assert_equal [ ([ @one, @two ] - [ drawn ]).sole ], outcome.runner_ups.map(&:option)
    assert_equal 0, outcome.margin
    assert outcome.near_miss?
  end

  test "uses the snapshot, not votes cast after finalizing" do
    @poll.finalize!(@one)
    PollVote.new(poll_option: @two, user: users(:three)).save!(validate: false)

    assert_equal 2, PollOutcome.new(@poll.reload).total_votes
  end

  test "infers legacy polls from votes and the session's book" do
    @poll.book_read.update!(book: @one.book)
    @poll.update!(finalized_at: Time.current) # legacy: no selected option, method or results

    outcome = PollOutcome.new(@poll.reload)
    assert_equal @one, outcome.picked.option
    assert_equal :tie, outcome.settled_by

    vote(@one, users(:three))
    assert_equal :majority, PollOutcome.new(@poll.reload).settled_by
  end

  test "nothing is settled before finalizing" do
    assert_nil PollOutcome.new(@poll).settled_by
  end

  private

  def vote(option, user)
    PollVote.new(poll_option: option, user: user).save!(validate: false)
  end
end
