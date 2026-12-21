require "test_helper"

class PollFinalizeTest < ActiveSupport::TestCase
  setup do
    @poll = polls(:one) # options one and two, one vote each: a tie
  end

  test "draw! picks one of the tied options once and records it" do
    drawn = @poll.draw!

    assert_includes [ poll_options(:one), poll_options(:two) ], drawn
    @poll.reload
    assert @poll.picked_by_draw?
    assert_equal drawn, @poll.selected_poll_option
    assert_equal drawn.book_id, @poll.book_read.reload.book_id
    assert_equal({ poll_options(:one).id.to_s => 1, poll_options(:two).id.to_s => 1 }, @poll.results)

    assert_nil @poll.draw!, "a finalized poll can't be drawn again"
    assert_not @poll.finalize!(poll_options(:two))
  end

  test "draw! does nothing without a tie" do
    PollVote.new(poll_option: poll_options(:one), user: users(:three)).save!(validate: false)

    assert_nil @poll.draw!
    assert_not @poll.reload.finalized?
  end

  test "a request holding an outdated copy of the poll can't replace the result" do
    outdated = Poll.find(@poll.id)
    also_outdated = Poll.find(@poll.id)
    drawn = @poll.draw!
    other = ([ poll_options(:one), poll_options(:two) ] - [ drawn ]).sole

    assert_nil outdated.draw!
    assert_not also_outdated.finalize!(other)
    assert_equal drawn, @poll.reload.selected_poll_option
    assert_equal drawn.book_id, @poll.book_read.reload.book_id
  end

  test "a poll nobody voted in has no leader and nothing to draw" do
    PollVote.where(poll_option: @poll.poll_options).delete_all

    assert_empty @poll.winning_options
    assert_nil @poll.draw!
    assert_not @poll.reload.finalized?

    assert @poll.finalize!(poll_options(:one))
    assert @poll.reload.picked_by_organizer_choice?
    assert_not PollOutcome.new(@poll).tie?
  end

  test "finalize! records a majority for the sole leader" do
    PollVote.new(poll_option: poll_options(:one), user: users(:three)).save!(validate: false)

    assert @poll.finalize!(poll_options(:one))
    assert @poll.reload.picked_by_majority?
  end

  test "finalize! records the organizer's choice otherwise" do
    assert @poll.finalize!(poll_options(:two))
    assert @poll.reload.picked_by_organizer_choice?
  end
end
