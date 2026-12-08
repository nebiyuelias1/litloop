require "net/http"
require "uri"

module BookLookup
  module Providers
    class OpenLibrary
      OPEN_LIBRARY_URL = "https://openlibrary.org/search.json"
      ExternalServiceError = Class.new(StandardError)

      # Open Library uses ISO 639-2 codes; the catalogue and Google Books use 639-1.
      LANGUAGE_CODES = {
        "amh" => "am", "eng" => "en", "orm" => "om", "tir" => "ti", "som" => "so",
        "ara" => "ar", "fre" => "fr", "fra" => "fr", "ger" => "de", "deu" => "de",
        "spa" => "es", "ita" => "it", "por" => "pt", "rus" => "ru", "chi" => "zh",
        "zho" => "zh", "jpn" => "ja", "kor" => "ko", "hin" => "hi", "swa" => "sw"
      }.freeze

      # query: free text from a search box; title/author: a structured lookup.
      def initialize(title: nil, author: nil, max_candidates:, query: nil)
        @query = query
        @title = title
        @author = author
        @max_candidates = max_candidates
      end

      # nil when the provider couldn't answer (error, timeout, open circuit),
      # so callers can tell a failure from "no matches" ([]).
      def search
        return [] if @title.blank? && @query.blank?

        uri = URI(OPEN_LIBRARY_URL)
        uri.query = URI.encode_www_form(query_params)

        response = stoplight.run(method(:stoplight_fallback)) do
          request = Net::HTTP::Get.new(uri)
          response = Net::HTTP.start(uri.hostname, uri.port, use_ssl: true, read_timeout: 10, open_timeout: 5) do |http|
            http.request(request)
          end

          if response.is_a?(Net::HTTPSuccess)
            response
          else
            raise ExternalServiceError, "status=#{response.code} body=#{response.body.to_s[0, 500]}"
          end
        end
        return nil if response.nil?

        data = JSON.parse(response.body)
        docs = data.fetch("docs", [])

        docs.map { |doc| build_result(doc) }.compact
      rescue => e
        Rails.logger.error("OpenLibrary lookup error: #{e.message}")
        nil
      end

      private

      def query_params
        query_string = if @query.present?
          @query
        elsif @title.present? && @author.present?
          "title:#{@title} author:#{@author}"
        else
          @title.presence || @author.presence
        end

        {
          q: query_string,
          limit: @max_candidates,
          fields: "title,author_name,cover_i,isbn,publisher,first_publish_year,number_of_pages_median,subject,key,first_sentence,language"
        }
      end

      def build_result(doc)
        BookLookup::Result.new(
          title: doc["title"],
          author: Array(doc["author_name"]).join(", "),
          description: extract_description(doc),
          cover_image: cover_url(doc["cover_i"]),
          isbn: pick_isbn(doc["isbn"]),
          publisher: Array(doc["publisher"]).first,
          published_at: parse_published_at(doc["first_publish_year"]),
          page_count: doc["number_of_pages_median"],
          language: parse_language(doc["language"]),
          categories: doc["subject"],
          source: "open_library",
          source_url: open_library_url(doc["key"]),
          confidence: nil,
          candidates: nil
        )
      end

      # A work lists the languages of all its editions; only trust it when there's one.
      def parse_language(languages)
        languages = Array(languages)
        LANGUAGE_CODES[languages.first] if languages.one?
      end

      # A work lists every edition's ISBN; prefer one that passes its checksum, ISBN-13 first.
      def pick_isbn(isbns)
        isbns = Array(isbns)
        valid = isbns.select { |isbn| Books::DuplicateMatcher.valid_isbn(isbn) }
        valid.find { |isbn| isbn.delete("^0-9X").length == 13 } || valid.first || isbns.first
      end

      def extract_description(doc)
        first_sentence = doc["first_sentence"]
        return first_sentence if first_sentence.is_a?(String)
        return first_sentence.first if first_sentence.is_a?(Array)

        nil
      end

      def parse_published_at(value)
        return nil if value.blank?

        Date.new(value.to_i, 1, 1)
      rescue ArgumentError
        nil
      end

      def cover_url(cover_id)
        return nil if cover_id.blank?

        "https://covers.openlibrary.org/b/id/#{cover_id}-L.jpg"
      end

      def open_library_url(key)
        return nil if key.blank?

        "https://openlibrary.org#{key}"
      end

      def stoplight
        @stoplight ||= Stoplight(
          "book_lookup/open_library",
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
          Rails.logger.warn("OpenLibrary lookup failed: #{error.message}")
        else
          Rails.logger.warn("OpenLibrary lookup skipped because circuit is open")
        end
        nil
      end
    end
  end
end
