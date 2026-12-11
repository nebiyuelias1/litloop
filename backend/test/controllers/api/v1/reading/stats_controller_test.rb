require "test_helper"

class Api::V1::Reading::StatsControllerTest < ActionDispatch::IntegrationTest
  include ActiveSupport::Testing::TimeHelpers

  setup do
    @me = users(:one)
    @token, @raw = ApiToken.generate!(user: @me, name: "Kobo")
    @book = ReadingBook.for!(@me, "book-a")
    @book.update!(title: "Middlemarch", authors: "George Eliot", percent: 0.5, first_read_at: Time.utc(2026, 12, 6), last_read_at: Time.utc(2026, 12, 10, 23))
    ReadingEvent.create!(user: @me, reading_book: @book, client_id: "1", event: "open", percent: 0.0, occurred_at: Time.utc(2026, 12, 6, 12))
    ReadingEvent.create!(user: @me, reading_book: @book, client_id: "2", event: "close", percent: 0.5, occurred_at: Time.utc(2026, 12, 10, 23))
  end

  def get_stats(**params)
    get api_v1_reading_stats_path, params: params, headers: { "Authorization" => "Bearer #{@raw}" }
    response.parsed_body
  end

  test "requires a token" do
    get api_v1_reading_stats_path
    assert_response :unauthorized
  end

  test "returns daily activity, streaks, finished and current books" do
    travel_to Time.utc(2026, 12, 11, 2) do
      body = get_stats

      assert_response :success
      assert_equal "Etc/UTC", body["time_zone"]
      assert_equal [ { "date" => "2026-12-10", "progress" => 0.5 } ], body["daily"]
      assert_equal({ "current" => 1, "longest" => 1 }, body["streak"])
      assert_equal({ "by_month" => {}, "by_year" => {}, "books" => [] }, body["finished"])
      current = body["currently_reading"].sole
      assert_equal "Middlemarch", current["title"]
      assert_equal "book-a", current["id"]
      # Started Dec 6: 0.5 over 6 days, 0.5 left → 6 more days.
      assert_equal "2026-12-17", current["estimated_finish_on"]
    end
  end

  test "counts days in the requested time zone" do
    travel_to Time.utc(2026, 12, 11, 2) do
      body = get_stats(time_zone: "Asia/Tokyo")
      assert_equal "Asia/Tokyo", body["time_zone"]
      assert_equal "2026-12-11", body["daily"].sole["date"]

      assert_equal "Etc/UTC", get_stats(time_zone: "Mars/Olympus")["time_zone"]
    end
  end
end
