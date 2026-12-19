# frozen_string_literal: true

# Books laid out by the decade they first came out. Only decades with books get
# a slot, and each slot knows how many empty years it skips, so one old classic
# doesn't squash the recent books together. Uses first_published_year only:
# published_at is often the date of a later edition.
class BookTimeline
  # years: the decade's years, BC ones negative (370s BC is -379..-370).
  # gap: whole empty years between the previous slot's decade and this one.
  Slot = Data.define(:years, :books, :gap) do
    def bc? = years.end.negative?

    # 1990 for the 1990s, 370 for the 370s BC.
    def decade = years.minmax.map(&:abs).min.floor(-1)
  end

  attr_reader :books, :undated_count

  def initialize(books)
    @books = books.select(&:first_published_year).sort_by.with_index { |book, i| [ book.first_published_year, i ] }
    @undated_count = books.size - @books.size
  end

  # A timeline needs at least two different years.
  def any?
    books.any? && span.positive?
  end

  def oldest = books.first
  def newest = books.last

  def span = years_between(oldest.first_published_year, newest.first_published_year)

  def slots
    @slots ||= begin
      previous = nil
      books.group_by { |book| decade_of(book.first_published_year) }.map do |years, in_decade|
        gap = previous ? years_between(previous.end, years.begin) - 1 : 0
        previous = years
        Slot.new(years: years, books: in_decade, gap: gap)
      end
    end
  end

  private

  # There is no year 0 between 1 BC and AD 1.
  def years_between(from, to)
    from.negative? && to.positive? ? to - from - 1 : to - from
  end

  # The years that share all but the last digit: 375 BC is in the 370s BC.
  # The first decade on either side of year 0 has nine years.
  def decade_of(year)
    decade = year.abs.floor(-1)
    first, last = [ decade, 1 ].max, decade + 9
    year.negative? ? (-last..-first) : (first..last)
  end
end
