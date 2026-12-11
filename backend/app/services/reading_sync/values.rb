module ReadingSync
  # Turns what a device sent into safe values: strings cut to length, numbers
  # parsed and clamped. Devices run other people's firmware and old plugin
  # versions; anything odd becomes nil rather than an error.
  module Values
    MAX_PAGES = 1_000_000

    module_function

    def string(value, max)
      return unless value.is_a?(String) || value.is_a?(Numeric)

      value.to_s.scrub("").squish.first(max).presence
    end

    # Multi-line text (highlight text, notes): keeps line breaks.
    def text(value, max)
      return unless value.is_a?(String)

      value.scrub("").strip.first(max).presence
    end

    def integer(value, min: 0, max: MAX_PAGES)
      number = Float(value, exception: false) if value.is_a?(Numeric) || value.is_a?(String)
      return unless number&.finite?

      number.round.clamp(min, max)
    end

    def float(value, min:, max:)
      number = Float(value, exception: false) if value.is_a?(Numeric) || value.is_a?(String)
      return unless number&.finite?

      number.clamp(min, max)
    end

    # Device metadata for a ReadingBook.
    def book_metadata(book)
      book = {} unless book.respond_to?(:key?)
      {
        title: string(book[:title], 500),
        authors: string(book[:authors], 500),
        series: string(book[:series], 255),
        series_index: float(book[:series_index], min: 0, max: 100_000),
        language: string(book[:language], 20)
      }
    end
  end
end
