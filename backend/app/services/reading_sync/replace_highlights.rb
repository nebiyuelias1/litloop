module ReadingSync
  # Makes a ReadingBook's highlights exactly the set the device sent (PUT
  # /api/v1/reading/books/:book_id/highlights), so edits and deletions on the
  # device sync too. Highlights are matched on KOReader's creation timestamp:
  # unchanged ones keep their row, missing ones are deleted.
  class ReplaceHighlights
    MAX_HIGHLIGHTS = 5_000
    TEXT_MAX = 20_000

    Result = Data.define(:stored, :rejected)

    def initialize(user:, book_key:, highlights:, book: nil, now: Time.current)
      @user, @book_key, @highlights, @book_metadata, @now = user, book_key, highlights, book, now
    end

    def call
      rejected = []
      rows = {}
      @highlights.each_with_index do |raw, index|
        row = normalize(raw)
        if row
          rows[row[:koreader_created]] = row # the same timestamp twice: the later one wins
        else
          rejected << { index: index, error: "invalid_highlight" }
        end
      end

      ReadingHighlight.transaction do
        book = ReadingBook.for!(@user, @book_key)
        if @book_metadata
          book.assign_metadata(Values.book_metadata(@book_metadata))
          book.save! if book.changed?
        end

        book.reading_highlights.where.not(koreader_created: rows.keys).delete_all
        if rows.any?
          ReadingHighlight.upsert_all(rows.values.map { |row| row.merge(reading_book_id: book.id, created_at: @now, updated_at: @now) },
            unique_by: %i[reading_book_id koreader_created],
            update_only: %i[text note chapter page color])
        end
      end

      Result.new(stored: rows.size, rejected: rejected)
    end

    private

    def normalize(raw)
      return unless raw.respond_to?(:key?)

      created = Values.string(raw[:created], 40)
      return unless created

      {
        koreader_created: created,
        text: Values.text(raw[:text], TEXT_MAX),
        note: Values.text(raw[:note], TEXT_MAX),
        chapter: Values.string(raw[:chapter], 500),
        page: Values.integer(raw[:page], min: 0),
        color: Values.string(raw[:color], 30)
      }
    end
  end
end
