require "test_helper"

class Api::V1::Reading::EventsControllerTest < ActionDispatch::IntegrationTest
  include ActiveSupport::Testing::TimeHelpers

  BOOK = "5d41402abc4b2a76b9719d911017c592".freeze

  setup do
    @me = users(:one)
    @token, @raw = ApiToken.generate!(user: @me, name: "Kobo")
    @now = Time.zone.parse("2026-12-10 20:00")
  end

  def event(client_id, percent: 0.25, at: @now, kind: "suspend", book: { id: BOOK, title: "Middlemarch", authors: "George Eliot" }, **extra)
    { client_id: client_id, event: kind, book: book, page: (percent.to_f * 800).round, total_pages: 800,
      percent: percent, occurred_at: at.to_i }.merge(extra)
  end

  def send_events(events, token: @raw)
    post api_v1_reading_events_path, params: { events: events }, as: :json,
      headers: { "Authorization" => "Bearer #{token}" }
    response.parsed_body
  end

  test "requires a valid Bearer token" do
    post api_v1_reading_events_path, params: { events: [] }, as: :json
    assert_response :unauthorized
    assert_equal "invalid_token", response.parsed_body["error"]
    assert_match(/Bearer/, response.headers["WWW-Authenticate"])

    send_events([], token: "lit_wrong")
    assert_response :unauthorized
  end

  test "revoked tokens are refused" do
    @token.revoke!
    send_events([])
    assert_response :unauthorized
  end

  test "tokens of another scope are refused" do
    @token.update_column(:scope, "something_else")
    send_events([])
    assert_response :unauthorized
  end

  test "using a token updates last_used_at at most hourly" do
    travel_to @now do
      send_events([])
      assert_response :success
      assert_equal @now, @token.reload.last_used_at
    end
    travel_to @now + 30.minutes do
      send_events([])
      assert_equal @now, @token.reload.last_used_at
    end
  end

  test "stores events and keeps the book's latest progress and metadata" do
    travel_to @now + 1.hour do
      body = send_events([
        event("a", percent: 0.10, at: @now - 2.hours, kind: "open"),
        event("b", percent: 0.15, at: @now, book: { id: BOOK, title: "Middlemarch", authors: "George Eliot", series: "S", series_index: 2, language: "en" })
      ])

      assert_response :success
      assert_equal({ "accepted" => 2, "duplicates" => 0, "rejected" => [] }, body)
    end

    book = @me.reading_books.find_by!(book_key: BOOK)
    assert_equal "Middlemarch", book.title
    assert_equal "George Eliot", book.authors
    assert_equal 2.0, book.series_index
    assert_equal "en", book.language
    assert_equal 0.15, book.percent
    assert_equal 120, book.page
    assert_equal 800, book.total_pages
    assert_equal @now - 2.hours, book.first_read_at
    assert_equal @now, book.last_read_at
    assert_nil book.finished_at
    assert_equal [ @token.id ], ReadingEvent.where(user: @me).distinct.pluck(:api_token_id)
  end

  test "metadata from earlier events in a batch is kept when the latest one leaves it out" do
    travel_to @now do
      send_events([ event("a", at: @now - 1.minute, kind: "open"), event("b", book: { id: BOOK }) ])
    end

    book = @me.reading_books.sole
    assert_equal "Middlemarch", book.title
    assert_equal "George Eliot", book.authors
  end

  test "a resent batch is not stored twice" do
    batch = [ event("a", percent: 0.1, at: @now - 1.hour), event("b", percent: 0.2) ]
    travel_to @now do
      send_events(batch)
      body = assert_difference -> { ReadingEvent.count }, 1 do
        send_events(batch + [ event("c", percent: 0.3) ])
      end

      assert_equal({ "accepted" => 1, "duplicates" => 2, "rejected" => [] }, body)
      assert_equal 0.3, @me.reading_books.sole.percent
    end
  end

  test "duplicates within one batch count once" do
    travel_to @now do
      body = send_events([ event("a"), event("a") ])
      assert_equal 1, body["accepted"]
      assert_equal 1, body["duplicates"]
    end
  end

  test "client ids are per member" do
    other, other_raw = ApiToken.generate!(user: users(:two), name: "Kobo")
    travel_to @now do
      send_events([ event("a") ])
      body = send_events([ event("a") ], token: other_raw)
      assert_equal 1, body["accepted"]
    end
    assert_equal 1, other.user.reading_events.count
  end

  test "an older event arriving late doesn't roll progress back" do
    travel_to @now do
      send_events([ event("new", percent: 0.5, at: @now) ])
      send_events([ event("old", percent: 0.2, at: @now - 1.day, book: { id: BOOK, title: "Old title" }) ])
    end

    book = @me.reading_books.sole
    assert_equal 0.5, book.percent
    assert_equal "Middlemarch", book.title
    assert_equal @now - 1.day, book.first_read_at
  end

  test "finishing sets finished_at to the first event at 98% or more" do
    travel_to @now do
      send_events([ event("a", percent: 0.97, at: @now - 2.hours), event("b", percent: 0.985, at: @now - 1.hour), event("c", percent: 1.0) ])
    end

    assert_equal @now - 1.hour, @me.reading_books.sole.finished_at
  end

  test "values are validated and clamped" do
    travel_to @now do
      body = send_events([
        event("ok", percent: 7, page: 900_000, total_pages: 800),
        event("future", at: @now + 3.days),
        event("derived", percent: nil, page: 200, total_pages: 800),
        event("strings", percent: "0.5", page: "12", total_pages: "800", book: { id: BOOK, title: "  T  " * 200 }),
        event("unset-clock", at: Time.utc(1970, 1, 2)),
        event("bad-kind", kind: "explode"),
        event("", percent: 0.1),
        event("bad-book", book: { id: "../../etc/passwd" }),
        event("no-book", book: nil),
        event("bad-time", occurred_at: "yesterday"),
        "not an object"
      ])

      assert_equal 4, body["accepted"]
      assert_equal(
        [ [ 4, "invalid_occurred_at" ], [ 5, "invalid_event" ], [ 6, "invalid_client_id" ], [ 7, "invalid_book_id" ],
          [ 8, "invalid_book_id" ], [ 9, "invalid_occurred_at" ], [ 10, "invalid_event" ] ],
        body["rejected"].map { |r| [ r["index"], r["error"] ] })
    end

    events = ReadingEvent.where(user: @me).index_by(&:client_id)
    assert_equal 1.0, events["ok"].percent
    assert_equal 800, events["ok"].page
    assert_equal @now + 5.minutes, events["future"].occurred_at
    assert_equal 0.25, events["derived"].percent
    assert_equal 0.5, events["strings"].percent
    assert_equal 12, events["strings"].page
    assert_operator @me.reading_books.sole.title.length, :<=, 500
  end

  test "batches are limited to 100 events" do
    send_events(Array.new(101) { |i| event("e#{i}") })
    assert_response :unprocessable_content
    assert_equal "too_many_events", response.parsed_body["error"]
  end

  test "events must be an array" do
    post api_v1_reading_events_path, params: { events: "nope" }, as: :json, headers: { "Authorization" => "Bearer #{@raw}" }
    assert_response :unprocessable_content
    assert_equal "invalid_events", response.parsed_body["error"]
  end

  test "oversized bodies are refused before parsing" do
    post api_v1_reading_events_path, params: { events: [], padding: "x" * 600.kilobytes }, as: :json,
      headers: { "Authorization" => "Bearer #{@raw}" }
    assert_response :content_too_large
    assert_equal "payload_too_large", response.parsed_body["error"]
  end
end
