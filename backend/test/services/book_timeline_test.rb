require "test_helper"

class BookTimelineTest < ActiveSupport::TestCase
  test "groups books by decade and measures the empty years between" do
    old, a, b, recent = [ 1915, 1999, 1990, 2022 ].map { |year| book(year) }
    timeline = BookTimeline.new([ recent, a, old, book(nil), b ])

    assert timeline.any?
    assert_equal 107, timeline.span
    assert_equal [ old, recent ], [ timeline.oldest, timeline.newest ]
    assert_equal 1, timeline.undated_count
    assert_equal [ [ 1910, [ old ], 0 ], [ 1990, [ b, a ], 70 ], [ 2020, [ recent ], 20 ] ],
      timeline.slots.map { |slot| [ slot.decade, slot.books, slot.gap ] }
  end

  test "needs two different years, and never uses the edition date" do
    assert_not BookTimeline.new([]).any?
    assert_not BookTimeline.new([ book(1990), book(1990) ]).any?
    assert_not BookTimeline.new([ book(1990), Book.new(published_at: Date.new(2014)) ]).any?
  end

  test "BC years sort first, and there is no year 0" do
    timeline = BookTimeline.new([ book(1), book(-1), book(-375) ])
    assert_equal 375, timeline.span
    assert_equal [ [ 370, true, 0 ], [ 0, true, 360 ], [ 0, false, 0 ] ],
      timeline.slots.map { |slot| [ slot.decade, slot.bc?, slot.gap ] }
    assert_equal 1, BookTimeline.new([ book(1), book(-1) ]).span
  end

  test "BC years are in the decade they are written with" do
    { -370 => 370, -379 => 370, -380 => 380, -10 => 10, -9 => 0 }.each do |year, decade|
      assert_equal decade, BookTimeline.new([ book(year) ]).slots.sole.decade, year
    end
  end

  private

  def book(year) = Book.new(title: "Book #{year}", first_published_year: year)
end
