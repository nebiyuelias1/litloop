require "test_helper"

class ReadsCalendarTest < ActiveSupport::TestCase
  test "parses a year and falls back to the current one" do
    assert_equal 2025, ReadsCalendar.parse_year("2025")
    assert_equal Time.zone.today.year, ReadsCalendar.parse_year("nonsense")
    assert_equal Time.zone.today.year, ReadsCalendar.parse_year("1850")
    assert_equal Time.zone.today.year, ReadsCalendar.parse_year(nil)
  end

  test "lays the year out in whole weeks with a label where each month starts" do
    calendar = ReadsCalendar.new(year: 2031, scope: BookRead.none)

    assert calendar.weeks.all? { |week| week.size == 7 }
    assert_operator calendar.weeks.first.first, :<=, Date.new(2031, 1, 1)
    assert_operator calendar.weeks.last.last, :>=, Date.new(2031, 12, 31)
    assert_equal 12, calendar.month_labels.size
    assert_equal (1..12).to_a, calendar.month_labels.values.map(&:month)
  end

  test "files reads by date, shades by count and offers their years" do
    read = book_reads(:one)
    read.update_column(:meetup_time, Time.zone.local(2031, 3, 14, 18, 30))
    other = book_reads(:two)
    other.update_column(:meetup_time, Time.zone.local(2031, 3, 14, 20, 0))
    calendar = ReadsCalendar.new(year: 2031, scope: BookRead.where(id: [ read.id, other.id ]))

    assert_equal "month", calendar.grain, "two meetups read best by month"
    assert_equal [ read, other ], calendar.reads_in(Date.new(2031, 3, 1))
    assert_equal 2, calendar.level(Date.new(2031, 3, 1))
    assert_equal 0, calendar.level(Date.new(2031, 4, 1))
    assert_equal 2, calendar.total
    assert_equal Date.new(2031, 3, 1), calendar.selected_bucket

    by_day = ReadsCalendar.new(year: 2031, grain: "day", scope: BookRead.where(id: [ read.id, other.id ]))
    assert_equal [ read, other ], by_day.reads_in(Date.new(2031, 3, 14))
    assert_equal Date.new(2031, 3, 14), by_day.selected_bucket
    assert_includes calendar.years, 2031
    assert_includes calendar.years, Time.zone.today.year
  end

  test "picks days, weeks or months from how often the meetups happen" do
    club = book_clubs(:one)
    make = ->(dates) do
      dates.map { |date| BookRead.new(book_club: club, host: users(:one), book: books(:one), meetup_location: "Cafe", meetup_time: date.in_time_zone.change(hour: 18)).tap { |read| read.save!(validate: false) } }
    end
    weekly = make.call((0..10).map { |i| Date.new(2032, 1, 5) + (7 * i) })
    monthly = make.call((1..6).map { |month| Date.new(2033, month, 10) })
    daily = make.call((0..10).map { |i| Date.new(2034, 2, 1) + (2 * i) })

    assert_equal "week", ReadsCalendar.new(year: 2032, scope: BookRead.where(id: weekly)).grain
    assert_equal "month", ReadsCalendar.new(year: 2033, scope: BookRead.where(id: monthly)).grain
    assert_equal "day", ReadsCalendar.new(year: 2034, scope: BookRead.where(id: daily)).grain
    assert_equal "day", ReadsCalendar.new(year: 2033, grain: "day", scope: BookRead.where(id: monthly)).grain
    assert_includes 52..54, ReadsCalendar.new(year: 2032, grain: "week", scope: BookRead.none).buckets.size
    assert_equal 12, ReadsCalendar.new(year: 2032, grain: "month", scope: BookRead.none).buckets.size
  end
end
