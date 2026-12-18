# frozen_string_literal: true

# Books laid out by the decade they first came out. Only decades with books get
# a slot, and each slot knows how many empty years it skips, so one old classic
# doesn't squash the recent books together. Uses first_published_year only:
# published_at is often the date of a later edition.
class BookTimeline
  # gap: whole empty years between the previous slot's decade and this one.
  Slot = Struct.new(:decade, :books, :gap, keyword_init: true)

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

  def span
    years = newest.first_published_year - oldest.first_published_year
    # There is no year 0 between 1 BC and AD 1.
    oldest.first_published_year.negative? && newest.first_published_year.positive? ? years - 1 : years
  end

  def slots
    @slots ||= begin
      previous = nil
      books.group_by { |book| book.first_published_year.floor(-1) }.map do |decade, in_decade|
        gap = previous ? decade - previous - 10 : 0
        previous = decade
        Slot.new(decade: decade, books: in_decade, gap: gap)
      end
    end
  end
end
