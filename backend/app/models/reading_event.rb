# One progress snapshot from a linked device: the book was opened, the
# device went to sleep, or the book was closed. client_id is made on the
# device; with the unique index on (user_id, client_id) a resent batch adds
# nothing.
class ReadingEvent < ApplicationRecord
  # A string column, not an enum: "open" would shadow Kernel#open.
  EVENTS = %w[open suspend close].freeze

  belongs_to :user
  belongs_to :reading_book
  belongs_to :api_token, optional: true

  validates :client_id, presence: true
  validates :event, inclusion: { in: EVENTS }
  validates :occurred_at, presence: true
end
