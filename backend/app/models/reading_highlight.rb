# A highlight (and its note) in a ReadingBook. The device sends a book's
# whole set each time (ReadingSync::ReplaceHighlights); koreader_created,
# KOReader's own creation timestamp, tells them apart.
class ReadingHighlight < ApplicationRecord
  belongs_to :reading_book

  validates :koreader_created, presence: true
end
