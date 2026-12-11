require "test_helper"

class ReadingStatsTest < ActiveSupport::TestCase
  UTC = ActiveSupport::TimeZone["UTC"]
  TOKYO = ActiveSupport::TimeZone["Asia/Tokyo"]       # UTC+9
  LA = ActiveSupport::TimeZone["America/Los_Angeles"] # UTC-8 in December

  setup do
    @user = users(:one)
    @book = ReadingBook.for!(@user, "book-a")
    @seq = 0
  end

  def read(at, percent, book: @book)
    at = Time.utc(*at) if at.is_a?(Array)
    @seq += 1
    ReadingEvent.create!(user: @user, reading_book: book, client_id: "c#{@seq}", event: "suspend",
      percent: percent, occurred_at: at)
  end

  def stats(now, zone: UTC)
    ReadingStats.new(@user, zone: zone, now: Time.utc(*now))
  end

  test "daily progress counts only gains past the furthest point reached" do
    read([ 2026, 12, 1, 9 ], 0.10)  # where they started: not progress
    read([ 2026, 12, 1, 21 ], 0.15)
    read([ 2026, 12, 2, 9 ], 0.12)  # went back
    read([ 2026, 12, 2, 21 ], 0.14) # still behind 0.15
    read([ 2026, 12, 3, 21 ], 0.20)

    daily = stats([ 2026, 12, 3, 22 ]).daily_progress
    assert_equal [ Date.new(2026, 12, 1), Date.new(2026, 12, 3) ], daily.keys
    assert_in_delta 0.05, daily[Date.new(2026, 12, 1)]
    assert_in_delta 0.05, daily[Date.new(2026, 12, 3)]
  end

  test "progress in several books on a day adds up" do
    other = ReadingBook.for!(@user, "book-b")
    read([ 2026, 12, 1, 8 ], 0.0)
    read([ 2026, 12, 1, 9 ], 0.10)
    read([ 2026, 12, 1, 8 ], 0.50, book: other)
    read([ 2026, 12, 1, 10 ], 0.55, book: other)

    assert_in_delta 0.15, stats([ 2026, 12, 1, 22 ]).daily_progress[Date.new(2026, 12, 1)]
  end

  test "streaks: current counts back from today, or from yesterday until today has reading" do
    read([ 2026, 12, 1, 8 ], 0.0)
    [ 2, 3, 4 ].each_with_index { |day, i| read([ 2026, 12, day, 20 ], 0.1 * (i + 1)) }
    [ 7, 8 ].each_with_index { |day, i| read([ 2026, 12, day, 20 ], 0.5 + 0.1 * i) }

    assert_equal 2, stats([ 2026, 12, 8, 21 ]).current_streak  # read today
    assert_equal 2, stats([ 2026, 12, 9, 10 ]).current_streak  # not yet today
    assert_equal 0, stats([ 2026, 12, 10, 10 ]).current_streak # missed yesterday
    assert_equal 3, stats([ 2026, 12, 10, 10 ]).longest_streak
  end

  test "no reading means no streaks" do
    assert_equal 0, stats([ 2026, 12, 10, 10 ]).current_streak
    assert_equal 0, stats([ 2026, 12, 10, 10 ]).longest_streak
    assert_empty stats([ 2026, 12, 10, 10 ]).heatmap
  end

  test "days are counted in the member's time zone" do
    read([ 2026, 12, 1, 12 ], 0.0)
    # 23:30 UTC on Dec 1 is Dec 2 in Tokyo; 02:00 UTC on Dec 3 is still Dec 2 in Los Angeles.
    read([ 2026, 12, 1, 23, 30 ], 0.1)
    read([ 2026, 12, 3, 2 ], 0.2)

    assert_equal [ Date.new(2026, 12, 1), Date.new(2026, 12, 3) ], stats([ 2026, 12, 3, 3 ]).daily_progress.keys
    assert_equal [ Date.new(2026, 12, 2), Date.new(2026, 12, 3) ], stats([ 2026, 12, 3, 3 ], zone: TOKYO).daily_progress.keys
    assert_equal [ Date.new(2026, 12, 1), Date.new(2026, 12, 2) ], stats([ 2026, 12, 3, 3 ], zone: LA).daily_progress.keys

    # Two separate days in UTC; consecutive days in Tokyo.
    assert_equal 1, stats([ 2026, 12, 3, 3 ]).longest_streak
    assert_equal 2, stats([ 2026, 12, 3, 3 ], zone: TOKYO).longest_streak
    # Reading two calendar days running in Los Angeles is one day's streak in Tokyo, and vice versa.
    assert_equal 2, stats([ 2026, 12, 3, 3 ], zone: LA).current_streak
  end

  test "whether today has begun depends on the zone" do
    read([ 2026, 12, 1, 12 ], 0.0)
    read([ 2026, 12, 1, 20 ], 0.1) # Dec 1 in UTC, Dec 2 05:00 in Tokyo
    now = [ 2026, 12, 2, 16 ]      # Dec 2 in UTC, Dec 3 01:00 in Tokyo

    assert_equal 1, stats(now).current_streak            # yesterday counts until today ends
    assert_equal 1, stats(now, zone: TOKYO).current_streak
    assert_equal 0, stats([ 2026, 12, 3, 16 ], zone: TOKYO).current_streak # Dec 4 in Tokyo
  end

  test "heatmap covers the past year" do
    read([ 2025, 6, 1, 12 ], 0.0)
    read([ 2025, 6, 2, 12 ], 0.1)
    read([ 2026, 12, 1, 12 ], 0.2)

    assert_equal [ Date.new(2026, 12, 1) ], stats([ 2026, 12, 10, 12 ]).heatmap.keys
  end

  test "finished books by month and year, in the member's zone" do
    ReadingBook.for!(@user, "f1").update!(title: "One", percent: 1.0, finished_at: Time.utc(2026, 11, 30, 20))
    ReadingBook.for!(@user, "f2").update!(title: "Two", percent: 0.99, finished_at: Time.utc(2026, 12, 5))
    ReadingBook.for!(@user, "f3").update!(title: "Three", percent: 1.0, finished_at: Time.utc(2025, 12, 31, 20))

    assert_equal({ "2026-12" => 1, "2026-11" => 1, "2025-12" => 1 }, stats([ 2026, 12, 10 ]).finished_by_month)
    assert_equal({ "2026-12" => 2, "2026-01" => 1 }, stats([ 2026, 12, 10 ], zone: TOKYO).finished_by_month)
    assert_equal({ "2026" => 2, "2025" => 1 }, stats([ 2026, 12, 10 ]).finished_by_year)
    assert_equal({ "2026" => 3 }, stats([ 2026, 12, 10 ], zone: TOKYO).finished_by_year)
  end

  test "currently reading: unfinished books read in the past 30 days" do
    @book.update!(title: "Current", percent: 0.4, last_read_at: Time.utc(2026, 12, 9))
    ReadingBook.for!(@user, "stale").update!(percent: 0.4, last_read_at: Time.utc(2026, 10, 1))
    ReadingBook.for!(@user, "done").update!(percent: 1.0, last_read_at: Time.utc(2026, 12, 9), finished_at: Time.utc(2026, 12, 9))
    ReadingBook.for!(@user, "unopened").update!(percent: 0.0, last_read_at: Time.utc(2026, 12, 9))

    assert_equal [ "book-a" ], stats([ 2026, 12, 10 ]).currently_reading.map(&:book_key)
  end

  test "estimated finish from the recent daily pace" do
    @book.update!(first_read_at: Time.utc(2026, 11, 1), percent: 0.5)
    read([ 2026, 11, 1, 12 ], 0.0)
    read([ 2026, 11, 20, 12 ], 0.22) # before the 14-day window
    read([ 2026, 12, 1, 12 ], 0.36)
    read([ 2026, 12, 10, 12 ], 0.50)
    s = stats([ 2026, 12, 10, 18 ])

    # 0.28 over the 14 days ending Dec 10 → 0.02/day; 0.5 left → 25 days.
    assert_in_delta 0.02, s.daily_pace(@book)
    assert_equal Date.new(2027, 1, 4), s.estimated_finish_on(@book)
  end

  test "a book started within the window is paced over the days since it started" do
    @book.update!(first_read_at: Time.utc(2026, 12, 6), percent: 0.25)
    read([ 2026, 12, 6, 12 ], 0.0)
    read([ 2026, 12, 10, 12 ], 0.25)
    s = stats([ 2026, 12, 10, 18 ])

    assert_in_delta 0.05, s.daily_pace(@book)
    assert_equal Date.new(2026, 12, 25), s.estimated_finish_on(@book)
  end

  test "no recent progress, no estimate" do
    @book.update!(first_read_at: Time.utc(2026, 10, 1), percent: 0.3)
    read([ 2026, 10, 1, 12 ], 0.0)
    read([ 2026, 10, 2, 12 ], 0.3)

    assert_nil stats([ 2026, 12, 10 ]).estimated_finish_on(@book)
  end

  test "other members' reading doesn't count" do
    other_book = ReadingBook.for!(users(:two), "book-a")
    ReadingEvent.create!(user: users(:two), reading_book: other_book, client_id: "x1", event: "open", percent: 0, occurred_at: Time.utc(2026, 12, 1))
    ReadingEvent.create!(user: users(:two), reading_book: other_book, client_id: "x2", event: "close", percent: 0.5, occurred_at: Time.utc(2026, 12, 1, 1))

    assert_empty stats([ 2026, 12, 2 ]).daily_progress
  end
end
