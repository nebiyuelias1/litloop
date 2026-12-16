# frozen_string_literal: true

# The countries a club has "explored": the authors' countries of the books it
# has read in past sessions. A re-read counts once; sessions without a book
# (an undecided poll, a swap) don't count.
class ClubCountries
  Country = Struct.new(:code, :books, keyword_init: true) do
    def count = books.size
    def name = CountryCodes.name_for(code)
    def flag = CountryCodes.flag_for(code)
    def region = CountryCodes.region_for(code)
  end

  # past_reads: the club's past BookReads with :book loaded.
  def initialize(past_reads)
    @books = past_reads.filter_map(&:book).uniq
  end

  # Most-read first, then by name.
  def countries
    @countries ||= @books
      .select { |book| book.country_of_origin.present? }
      .group_by(&:country_of_origin)
      .map { |code, books| Country.new(code: code, books: books.sort_by(&:title)) }
      .sort_by { |country| [ -country.count, country.name.to_s ] }
  end

  def regions
    countries.filter_map(&:region).uniq
  end

  # Books read whose author's country isn't set yet.
  def unmapped_count
    @books.count { |book| book.country_of_origin.blank? }
  end

  def books_read?
    @books.any?
  end

  def any?
    countries.any?
  end
end
