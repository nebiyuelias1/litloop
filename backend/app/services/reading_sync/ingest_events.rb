module ReadingSync
  # Stores a batch of progress events from a device (POST
  # /api/v1/reading/events) and brings each ReadingBook up to date.
  #
  # Idempotent: events are keyed on (user, client_id), so a batch the device
  # resends after a lost response adds nothing. Events that can't be used are
  # reported back in `rejected` and dropped; the device needn't resend them.
  class IngestEvents
    MAX_EVENTS = 100
    # Before this, the device's clock wasn't set (Kobos reset to 1970).
    EARLIEST = Time.utc(2010, 1, 1)
    # A device clock running fast is trusted up to this far ahead, then clamped.
    CLOCK_SKEW = 5.minutes

    Result = Data.define(:accepted, :duplicates, :rejected)

    def initialize(user:, api_token: nil, events:, now: Time.current)
      @user, @api_token, @events, @now = user, api_token, events, now
    end

    def call
      rejected = []
      valid = []
      @events.each_with_index do |raw, index|
        event, error = normalize(raw)
        if error
          rejected << { index: index, client_id: (raw[:client_id] if raw.respond_to?(:key?) && raw[:client_id].is_a?(String)), error: error }.compact
        else
          valid << event
        end
      end

      unique = valid.uniq { |event| event[:client_id] }
      accepted = 0
      ReadingEvent.transaction do
        books = unique.map { |event| event[:book_key] }.uniq.index_with { |key| ReadingBook.for!(@user, key) }
        accepted = insert_events(unique, books)
        unique.group_by { |event| event[:book_key] }.each { |key, events| update_book(books.fetch(key), events) }
      end

      Result.new(accepted: accepted, duplicates: valid.size - accepted, rejected: rejected)
    end

    private

    def normalize(raw)
      return [ nil, "invalid_event" ] unless raw.respond_to?(:key?)

      client_id = raw[:client_id]
      return [ nil, "invalid_client_id" ] unless client_id.is_a?(String) && client_id.match?(/\A[\x21-\x7e]{1,100}\z/)
      return [ nil, "invalid_event" ] unless ReadingEvent::EVENTS.include?(raw[:event])

      book = raw[:book]
      book_key = book[:id] if book.respond_to?(:key?)
      return [ nil, "invalid_book_id" ] unless ReadingBook.valid_key?(book_key)

      occurred_at = occurred_at(raw[:occurred_at])
      return [ nil, "invalid_occurred_at" ] unless occurred_at

      total_pages = Values.integer(raw[:total_pages], min: 0)
      total_pages = nil if total_pages&.zero?
      page = Values.integer(raw[:page], min: 0, max: total_pages || Values::MAX_PAGES)
      percent = Values.float(raw[:percent], min: 0.0, max: 1.0)
      percent ||= (page.to_f / total_pages).clamp(0.0, 1.0) if page && total_pages

      [ {
        client_id: client_id, event: raw[:event], book_key: book_key, metadata: Values.book_metadata(book),
        page: page, total_pages: total_pages, percent: percent, occurred_at: occurred_at
      }, nil ]
    end

    def occurred_at(value)
      seconds = Values.float(value, min: 0, max: 2**40)
      return unless seconds

      time = Time.zone.at(seconds.floor)
      return if time < EARLIEST

      [ time, @now + CLOCK_SKEW ].min
    end

    # Returns how many were new.
    def insert_events(events, books)
      return 0 if events.empty?

      rows = events.map do |event|
        event.slice(:client_id, :event, :page, :total_pages, :percent, :occurred_at).merge(
          user_id: @user.id, reading_book_id: books.fetch(event[:book_key]).id, api_token_id: @api_token&.id,
          created_at: @now, updated_at: @now)
      end
      ReadingEvent.insert_all(rows, unique_by: %i[user_id client_id], returning: %i[id]).rows.size
    end

    # Resent events are applied again too: harmless, as only events at least
    # as new as the book's last one set progress, and finished_at only ever
    # moves earlier.
    def update_book(book, events)
      events = events.sort_by { |event| event[:occurred_at] }
      newer = book.last_read_at ? events.select { |event| event[:occurred_at] >= book.last_read_at } : events

      book.first_read_at = [ book.first_read_at, events.first[:occurred_at] ].compact.min
      # In order, skipping blanks: an event without a title keeps an earlier one's.
      (newer.presence || (book.title.blank? ? events : [])).each { |event| book.assign_metadata(event[:metadata]) }
      if (latest = newer.last)
        book.last_read_at = latest[:occurred_at]
        book.page = latest[:page] if latest[:page]
        book.total_pages = latest[:total_pages] if latest[:total_pages]
        book.percent = latest[:percent] if latest[:percent]
      end

      finished = events.find { |event| event[:percent].to_f >= ReadingBook::FINISHED_PERCENT }
      book.finished_at = [ book.finished_at, finished[:occurred_at] ].compact.min if finished
      book.save!
    end
  end
end
