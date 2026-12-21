require "net/http"
require "uri"

module PlaceSearch
  # Search-as-you-type for meetup spots (cafés, libraries, addresses) using
  # Places API (New) Autocomplete. Only the place ID, name and the address line
  # from the suggestion are used, so no Place Details call is needed.
  class GooglePlaces
    AUTOCOMPLETE_URL = "https://places.googleapis.com/v1/places:autocomplete"
    MIN_QUERY_LENGTH = 3
    MAX_QUERY_LENGTH = 200
    # Google gives 10,000 free Autocomplete requests a month. 300 a day keeps
    # even a 31-day month at 9,300, so one busy day can't use up the month.
    DEFAULT_DAILY_LIMIT = 300
    ExternalServiceError = Class.new(StandardError)

    Result = Data.define(:place_id, :name, :address)

    def self.configured?
      ENV["GOOGLE_MAPS_API_KEY"].present?
    end

    def initialize(api_key: ENV["GOOGLE_MAPS_API_KEY"], daily_limit: ENV.fetch("GOOGLE_PLACES_DAILY_LIMIT", DEFAULT_DAILY_LIMIT).to_i)
      @api_key = api_key
      @daily_limit = daily_limit
    end

    # Returns an array of Results; empty when unconfigured, the query is too
    # short, or Google is unavailable (the host can still type a location).
    def search(query, language: I18n.locale)
      query = query.to_s.squish.first(MAX_QUERY_LENGTH)
      return [] if @api_key.blank? || query.length < MIN_QUERY_LENGTH
      response = stoplight.run(method(:stoplight_fallback)) do
        # Counted here so searches skipped by the open circuit don't use budget.
        next unless within_daily_limit?

        uri = URI(AUTOCOMPLETE_URL)
        request = Net::HTTP::Post.new(uri)
        request["Content-Type"] = "application/json"
        request["X-Goog-Api-Key"] = @api_key
        request.body = { input: query, languageCode: language.to_s }.to_json

        response = Net::HTTP.start(uri.hostname, uri.port, use_ssl: true, read_timeout: 5, open_timeout: 3) do |http|
          http.request(request)
        end

        if response.is_a?(Net::HTTPSuccess)
          response
        else
          raise ExternalServiceError, "status=#{response.code} body=#{response.body.to_s[0, 500]}"
        end
      end
      return [] if response.nil?

      JSON.parse(response.body).fetch("suggestions", []).filter_map { |suggestion| build_result(suggestion) }
    rescue => e
      Rails.logger.error("GooglePlaces search error: #{e.message}")
      []
    end

    private

    # Counts every call to Google, across all users, in a per-day (UTC) counter.
    # Past the limit the field falls back to plain text until tomorrow.
    # Fails open if the cache is unavailable: the daily quota set on the key in
    # Google Cloud is the backstop.
    def within_daily_limit?
      key = "place_search/google_places/requests/#{Time.now.utc.to_date.iso8601}"
      count = Rails.cache.increment(key, 1, expires_in: 2.days)
      return true if count.nil? || count <= @daily_limit

      Rails.logger.warn("GooglePlaces daily limit of #{@daily_limit} reached; skipping search") if count == @daily_limit + 1
      false
    end

    def build_result(suggestion)
      prediction = suggestion["placePrediction"]
      return if prediction.blank? || prediction["placeId"].blank?

      structured = prediction.fetch("structuredFormat", {})
      name = structured.dig("mainText", "text").presence || prediction.dig("text", "text")
      return if name.blank?

      Result.new(
        place_id: prediction["placeId"],
        name: name,
        address: structured.dig("secondaryText", "text").presence
      )
    end

    def stoplight
      @stoplight ||= Stoplight(
        "place_search/google_places",
        threshold: 3,
        cool_off_time: 60,
        tracked_errors: [
          ExternalServiceError,
          Net::OpenTimeout,
          Net::ReadTimeout,
          Timeout::Error,
          SocketError,
          Errno::ECONNRESET,
          Errno::ECONNREFUSED
        ]
      )
    end

    def stoplight_fallback(error)
      if error
        Rails.logger.warn("GooglePlaces search failed: #{error.message}")
      else
        Rails.logger.warn("GooglePlaces search skipped because circuit is open")
      end
      nil
    end
  end
end
