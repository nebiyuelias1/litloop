# Reading statistics from a member's synced e-reader progress (ReadingEvent),
# counted in days of `zone` (the member's time zone).
#
# Progress on a day is how far past their furthest point so far the member
# got in each book that day, summed: going back to re-read adds nothing, and
# the first event seen for a book only sets where they started (a book begun
# before the device was linked doesn't count as a day of reading).
class ReadingStats
  HEATMAP_DAYS = 365
  CURRENTLY_READING_WITHIN = 30.days
  PACE_WINDOW_DAYS = 14
  # Estimates further out than this aren't worth showing.
  MAX_ESTIMATE_DAYS = 3 * 365

  attr_reader :zone, :today

  def initialize(user, zone: Time.zone, now: Time.current)
    @user = user
    @zone = zone
    @now = now
    @today = now.in_time_zone(zone).to_date
  end

  # { Date => fraction of a book (summed over books) }, days with progress only.
  def daily_progress
    @daily_progress ||= progress_by_book.values.each_with_object(Hash.new(0.0)) do |days, totals|
      days.each { |date, amount| totals[date] += amount }
    end.sort.to_h
  end

  def heatmap(days: HEATMAP_DAYS)
    first = today - (days - 1)
    daily_progress.select { |date, _| date >= first && date <= today }
  end

  def current_streak
    days = daily_progress.keys.to_set
    day = days.include?(today) ? today : today - 1 # today isn't over yet
    streak = 0
    while days.include?(day)
      streak += 1
      day -= 1
    end
    streak
  end

  def longest_streak
    longest = run = 0
    previous = nil
    daily_progress.each_key do |date|
      run = previous && date == previous + 1 ? run + 1 : 1
      longest = [ longest, run ].max
      previous = date
    end
    longest
  end

  def finished_books
    @finished_books ||= @user.reading_books.finished.order(finished_at: :desc).to_a
  end

  # { "2026-12" => 2, ... } and { "2026" => 5, ... }
  def finished_by_month
    finished_books.map { |book| book.finished_at.in_time_zone(zone).strftime("%Y-%m") }.tally
  end

  def finished_by_year
    finished_books.map { |book| book.finished_at.in_time_zone(zone).year.to_s }.tally
  end

  def currently_reading
    @currently_reading ||= @user.reading_books.in_progress
      .where(last_read_at: (@now - CURRENTLY_READING_WITHIN)..)
      .order(last_read_at: :desc).to_a
  end

  # Fraction of the book a day, from the last PACE_WINDOW_DAYS days (or the
  # days since the member started it, if fewer). nil without recent progress.
  def daily_pace(book)
    window_start = today - (PACE_WINDOW_DAYS - 1)
    progress = progress_by_book.fetch(book.id, {}).sum { |date, amount| date.between?(window_start, today) ? amount : 0 }
    return unless progress.positive?

    started = book.first_read_at&.in_time_zone(zone)&.to_date || window_start
    days = (today - [ started, window_start ].max).to_i + 1
    progress / days
  end

  def estimated_finish_on(book)
    pace = daily_pace(book)
    return unless pace

    days_left = ((1.0 - book.percent.to_f) / pace).ceil
    today + days_left if days_left <= MAX_ESTIMATE_DAYS
  end

  def as_json(*)
    {
      time_zone: zone.tzinfo.name,
      today: today.iso8601,
      daily: heatmap.map { |date, progress| { date: date.iso8601, progress: progress.round(4) } },
      streak: { current: current_streak, longest: longest_streak },
      finished: {
        by_month: finished_by_month,
        by_year: finished_by_year,
        books: finished_books.map { |book| book_json(book).merge(finished_at: book.finished_at.iso8601) }
      },
      currently_reading: currently_reading.map do |book|
        book_json(book).merge(percent: book.percent, page: book.page, total_pages: book.total_pages,
          last_read_at: book.last_read_at&.iso8601, daily_pace: daily_pace(book)&.round(4),
          estimated_finish_on: estimated_finish_on(book)&.iso8601)
      end
    }
  end

  private

  def book_json(book)
    { id: book.book_key, title: book.title, authors: book.authors }
  end

  # { reading_book_id => { Date => progress } }
  def progress_by_book
    @progress_by_book ||= begin
      furthest = {}
      result = Hash.new { |hash, id| hash[id] = Hash.new(0.0) }
      @user.reading_events.where.not(percent: nil).order(:occurred_at, :id)
        .pluck(:reading_book_id, :occurred_at, :percent).each do |book_id, occurred_at, percent|
          if furthest[book_id].nil?
            furthest[book_id] = percent
          elsif percent > furthest[book_id]
            result[book_id][occurred_at.in_time_zone(zone).to_date] += percent - furthest[book_id]
            furthest[book_id] = percent
          end
        end
      result
    end
  end
end
