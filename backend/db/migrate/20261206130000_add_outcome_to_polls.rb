class AddOutcomeToPolls < ActiveRecord::Migration[8.0]
  def change
    # How the book was picked: majority, draw or organizer_choice. Nil for
    # polls finalized before this was recorded (PollOutcome infers those).
    add_column :polls, :selection_method, :integer
    # Votes per option id at the moment of finalizing.
    add_column :polls, :results, :json
  end
end
