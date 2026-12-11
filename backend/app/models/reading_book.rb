# An e-book a member reads on a linked device (KOReader), keyed by the
# device's checksum of the file (KOReader's partial_md5_checksum). Separate
# from Book, the shared catalogue: the metadata here is whatever the file
# says, and nothing ties it to a catalogue entry (yet).
#
# Holds the latest progress; ReadingEvent keeps the history the stats use.
class ReadingBook < ApplicationRecord
  # KOReader rarely reports exactly 100% (the last page may be a colophon).
  FINISHED_PERCENT = 0.98
  KEY_FORMAT = /\A[A-Za-z0-9_.-]{1,64}\z/

  belongs_to :user
  has_many :reading_events, dependent: :delete_all
  has_many :reading_highlights, dependent: :delete_all

  validates :book_key, presence: true, format: { with: KEY_FORMAT }

  scope :finished, -> { where.not(finished_at: nil) }
  scope :in_progress, -> { where(finished_at: nil).where("percent > 0") }

  def self.valid_key?(key)
    key.is_a?(String) && KEY_FORMAT.match?(key)
  end

  # Concurrent syncs of a new book both try to create it; the unique index
  # settles it and the loser reads the winner's row.
  def self.for!(user, book_key)
    user.reading_books.create_or_find_by!(book_key: book_key)
  end

  def finished?
    finished_at.present?
  end

  # Metadata the device sent, skipping blanks so a sparse event doesn't erase
  # what an earlier one filled in.
  def assign_metadata(metadata)
    assign_attributes(metadata.compact_blank.slice(:title, :authors, :series, :series_index, :language))
  end
end
