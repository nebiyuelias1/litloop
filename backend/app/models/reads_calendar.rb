# A year of club meetups laid out like a contribution graph. The square size
# follows how often the member meets: days for clubs that meet every few days,
# weeks for weekly ones, months for monthly ones (or pick one with `grain`).
# Each read is filed under its meetup date in the app's time zone.
class ReadsCalendar
  GRAINS = %w[day week month].freeze

  attr_reader :year, :grain

  # "2025" -> 2025; anything else (or an implausible year) -> the current year.
  def self.parse_year(value)
    year = Integer(value.to_s, exception: false)
    year && (2000..2100).cover?(year) ? year : Time.zone.today.year
  end

  def initialize(year:, scope:, grain: nil)
    @year = year
    @scope = scope
    @grain = GRAINS.include?(grain) ? grain : auto_grain
  end

  # The grain the year's meetups suggest: the typical (median) gap between
  # meetup days decides. Fewer than three meetup days reads best by month.
  def auto_grain
    @auto_grain ||= begin
      dates = dates_with_reads
      if dates.size < 3
        "month"
      else
        gaps = dates.each_cons(2).map { |a, b| (b - a).to_i }.sort
        median = gaps[gaps.size / 2]
        if median >= 21 then "month"
        elsif median >= 5 then "week"
        else "day"
        end
      end
    end
  end

  def first_day = Date.new(year, 1, 1)
  def last_day = Date.new(year, 12, 31)

  # Whole weeks covering the year, for the day grid; days outside it are padding.
  def weeks
    (first_day.beginning_of_week..last_day.end_of_week).each_slice(7).to_a
  end

  # The squares to draw, as the date each one starts on.
  def buckets
    case grain
    when "month" then (1..12).map { |month| Date.new(year, month, 1) }
    when "week" then weeks.map(&:first)
    else (first_day..last_day).to_a
    end
  end

  def bucket_for(date)
    case grain
    when "month" then date.beginning_of_month
    when "week" then date.beginning_of_week
    else date
    end
  end

  def in_year?(date) = date.year == year

  def reads_in(bucket)
    reads_by_bucket.fetch(bucket, [])
  end

  def buckets_with_reads
    reads_by_bucket.keys.sort
  end

  def dates_with_reads
    reads_by_date.keys.sort
  end

  def total
    reads_by_date.values.sum(&:size)
  end

  # 0-3 shade for a square, by how many meetups fell in it.
  def level(bucket)
    [ reads_in(bucket).size, 3 ].min
  end

  # A square is "upcoming" while any of its meetups is still ahead.
  def upcoming?(bucket)
    reads_in(bucket).any? { |read| read.meetup_time.future? }
  end

  # { square index => first-of-month date }, for month names over the week
  # columns of the day and week graphs.
  def month_labels
    weeks.each_with_index.filter_map do |week, index|
      first = week.find { |date| date.day == 1 && in_year?(date) }
      [ index, first ] if first
    end.to_h
  end

  # Years worth offering: any with meetups, plus this year and the one shown.
  def years
    (@scope.pluck(:meetup_time).compact.map { |time| time.in_time_zone.year } | [ today.year, year ]).sort.reverse
  end

  # The square listed under the graph when it opens: the current one, else the
  # next with meetups, else the most recent.
  def selected_bucket
    keys = buckets_with_reads
    current = bucket_for(today)
    return current if keys.include?(current)

    keys.find { |key| key > current } || keys.last
  end

  def today
    Time.zone.today
  end

  private

  def reads_by_date
    @reads_by_date ||= @scope
      .where(meetup_time: first_day.in_time_zone.beginning_of_day..last_day.in_time_zone.end_of_day)
      .includes(:book, :poll, :book_swap, book_club: { photo_attachment: :blob })
      .order(:meetup_time)
      .group_by { |read| read.meetup_time.in_time_zone.to_date }
  end

  def reads_by_bucket
    @reads_by_bucket ||= reads_by_date.each_with_object(Hash.new { |hash, key| hash[key] = [] }) do |(date, reads), by_bucket|
      by_bucket[bucket_for(date)].concat(reads)
    end
  end
end
