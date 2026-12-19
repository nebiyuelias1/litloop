# frozen_string_literal: true

# What a club has read and how it reads, over all time or one calendar year:
# the numbers behind the Insights tab and the club Wrapped. Only past
# sessions count. Each section returns nil (or an empty list) when there's
# nothing to say, so views can skip it.
class ClubStats
  Ranked = Struct.new(:item, :count, keyword_init: true)
  # A slice of the genre pie: its genres (several only in the last, "other"
  # slice), the books that have any of them, and its share of the pie (0-1).
  GenreSlice = Data.define(:genres, :books, :share) do
    # The slice's genres that a book has.
    def genres_of(book) = book.tags.filter_map { |tag| Genres[tag.name] } & genres
  end
  NAMED_GENRE_SLICES = 5

  attr_reader :club, :year

  # year: nil for all time. viewer decides whether member-level stats (names)
  # are included; see BookClub#private_info_visible_to?.
  def initialize(club, year: nil, viewer: nil, now: Time.current)
    @club = club
    @year = year
    @viewer = viewer
    @now = now
  end

  # Calendar years (newest first) that have past sessions.
  def self.years_for(club, now: Time.current)
    club.book_reads.where(meetup_time: ...now).pluck(:meetup_time)
      .map { |time| time.in_time_zone.year }.uniq.sort.reverse
  end

  def reads
    @reads ||= begin
      scope = club.book_reads.where(meetup_time: ...@now)
      scope = scope.where(meetup_time: period_range) if year
      scope.includes(
        { book: [ :authors, :tags ] },
        { poll: [ :selected_poll_option, { poll_options: [ :book, :suggested_by ] } ] },
        { book_read_rsvps: :user },
        { discussion_questions: :user }
      ).order(:meetup_time).to_a
    end
  end

  def any?
    reads.any?
  end

  def people_visible?
    club.private_info_visible_to?(@viewer)
  end

  # ---- reading ---------------------------------------------------------------

  def books
    @books ||= reads.filter_map(&:book).uniq
  end

  def sessions_count = reads.size

  # Sessions spent on a book the club had already read in this period.
  def rereads_count
    reads.count(&:book) - books.size
  end

  def pages
    return if books_with_pages.empty?

    { total: books_with_pages.sum(&:page_count), unknown_books: books.size - books_with_pages.size }
  end

  # The thickest and thinnest book and the average page count; nil when there
  # is nothing to compare.
  def book_lengths
    thinnest, thickest = books_with_pages.minmax_by(&:page_count)
    return if thinnest.nil? || thinnest.page_count == thickest.page_count

    { thickest: thickest, thinnest: thinnest, average: (pages[:total].to_f / books_with_pages.size).round }
  end

  # The books by the decade they first came out; nil unless their years differ.
  def timeline
    return @timeline if defined?(@timeline)

    timeline = BookTimeline.new(books)
    @timeline = (timeline if timeline.any?)
  end

  # Language code => books, most first. Some imports stored the English name
  # ("English") instead of the code.
  def languages
    codes = I18n.t("languages", locale: :en).to_h { |code, name| [ name.downcase, code.to_s ] }
    rank(books.filter_map { |book| book.language.presence }.map { |value| codes.fetch(value.downcase, value) })
  end

  # The books split by genre, largest slice first. A book with several genres
  # is divided evenly between them, so the slices add up to one whole. Genres
  # after the first few share a last slice.
  def genre_slices
    @genre_slices ||= begin
      by_genre = books.each_with_object({}) do |book, found|
        genres_of(book).each { |genre| (found[genre] ||= []) << book }
      end
      weights = by_genre.transform_values { |with_genre| with_genre.sum { |book| 1r / genres_of(book).size } }
      total = weights.values.sum
      largest = by_genre.keys.sort_by.with_index { |genre, index| [ -weights[genre], -by_genre[genre].size, index ] }

      groups = largest.first(NAMED_GENRE_SLICES).map { |genre| [ genre ] }
      groups << largest.drop(NAMED_GENRE_SLICES)
      groups.reject(&:empty?).map do |genres|
        GenreSlice.new(
          genres: genres,
          books: by_genre.values_at(*genres).flatten.uniq,
          share: (weights.values_at(*genres).sum / total).to_f
        )
      end
    end
  end

  def books_with_several_genres?
    books.any? { |book| genres_of(book).many? }
  end

  def books_without_genre
    books.select { |book| genres_of(book).empty? }
  end

  def countries
    @countries ||= ClubCountries.new(reads)
  end

  # Countries first read in this year (nil for all time).
  def new_countries
    return unless year

    before = club.book_reads.where(meetup_time: ...period_range.begin).includes(book: :authors)
    seen = ClubCountries.new(before).countries.map(&:code)
    countries.countries.reject { |country| seen.include?(country.code) }
  end

  # Months of the year (1-12) => sessions; only for a single year.
  def sessions_by_month
    return unless year

    counts = reads.group_by { |read| read.meetup_time.in_time_zone.month }.transform_values(&:size)
    (1..12).to_h { |month| [ month, counts.fetch(month, 0) ] }
  end

  # ---- authors ---------------------------------------------------------------

  def authors
    @authors ||= books.flat_map(&:authors).uniq
  end

  # Gender => authors (each person once), in a fixed order with unknown last.
  def author_genders
    return {} if authors.empty?

    tally = authors.map(&:gender).tally
    %w[woman man nonbinary unknown].to_h { |gender| [ gender, tally.fetch(gender, 0) ] }.select { |_, count| count.positive? }
  end

  # The author with the most books read, when one clearly leads.
  def most_read_author
    leader(books.flat_map(&:authors))
  end

  # ---- polls (a private club's only for its members) -------------------------

  def poll_outcomes
    return [] unless people_visible?

    @poll_outcomes ||= reads.filter_map(&:poll).select(&:finalized?).map { |poll| PollOutcome.new(poll) }
  end

  def polls
    return if poll_outcomes.empty?

    {
      count: poll_outcomes.size,
      votes: poll_outcomes.sum(&:total_votes),
      ties: poll_outcomes.count(&:tie?),
      draws: poll_outcomes.count { |outcome| outcome.settled_by == :draw }
    }
  end

  # Finalized polls where the runner-up tied, lost a draw or was one vote off.
  def near_misses
    poll_outcomes.select(&:near_miss?)
  end

  # ---- people (member names; only when people_visible?) ----------------------

  def going_rsvps
    @going_rsvps ||= reads.flat_map { |read| read.book_read_rsvps.select(&:going?) }
  end

  def average_going
    return if reads.empty? || going_rsvps.empty?

    (going_rsvps.size.to_f / reads.size).round(1)
  end

  # The session with the most RSVPs, and how many.
  def busiest_session
    read = reads.max_by { |r| r.book_read_rsvps.count(&:going?) }
    count = read&.book_read_rsvps&.count(&:going?).to_i
    Ranked.new(item: read, count: count) if count.positive?
  end

  def top_rsvpers(limit = 3)
    return [] unless people_visible?

    rank(going_rsvps.map(&:user)).first(limit)
  end

  def top_question_askers(limit = 3)
    return [] unless people_visible?

    rank(revealed_questions.filter_map(&:user)).first(limit)
  end

  # Members whose poll suggestions got picked, most first.
  def top_suggesters(limit = 3)
    return [] unless people_visible?

    picked = poll_outcomes.filter_map { |outcome| outcome.picked&.option&.suggested_by }
    rank(picked).first(limit)
  end

  def questions_count
    revealed_questions.size
  end

  # ---- rhythm ----------------------------------------------------------------

  # 0 (Sunday) - 6, when one day clearly leads.
  def favorite_weekday
    leader(reads.map { |read| read.meetup_time.in_time_zone.wday })&.item
  end

  # Days the club usually takes between meetups about a book. The median, so a
  # summer break doesn't count for much; needs three such days.
  def usual_gap
    days = book_reads.map { |read| read.meetup_time.to_date }.uniq
    return if days.size < 3

    gaps = days.each_cons(2).map { |from, to| (to - from).to_i }.sort
    ((gaps[(gaps.size - 1) / 2] + gaps[gaps.size / 2]) / 2.0).round
  end

  # Pages a day from one book's meetup to the next one's. Stretches spent on a
  # book without a page count are left out, and a book discussed over several
  # meetups counts once. Needs two books to say something about the club.
  def pages_per_day
    counted = days = total = 0
    book_reads.each_cons(2) do |previous, read|
      next unless pages_known?(read.book)

      days += (read.meetup_time.to_date - previous.meetup_time.to_date).to_i
      next if read.book == previous.book

      counted += 1
      total += read.book.page_count
    end
    return if counted < 2 || days.zero?

    [ (total.to_f / days).round, 1 ].max
  end

  # Where the club usually meets, when one place clearly leads. A private
  # club's meetup places are only for its members.
  def favorite_location
    return unless people_visible?

    leader(reads.filter_map { |read| read.meetup_location.to_s.squish.presence })
  end

  # ---- taste -----------------------------------------------------------------

  # The book club members rated highest (needs two ratings to count).
  def most_loved_book
    member_ids = (club.book_club_members.pluck(:user_id) | [ club.owner_id ]).compact
    averages = Rating.where(book_id: books.map(&:id), user_id: member_ids)
      .group(:book_id).having("COUNT(*) >= 2").average(:score)
    book_id, score = averages.max_by { |_, avg| avg }
    return unless book_id

    { book: books.find { |book| book.id == book_id }, score: score.round(1) }
  end

  private

  # Sessions about a book, in order: not book swaps or undecided polls.
  def book_reads
    @book_reads ||= reads.select(&:book)
  end

  def books_with_pages
    @books_with_pages ||= books.select { |book| pages_known?(book) }
  end

  def pages_known?(book) = book.page_count.to_i.positive? # imports store 0 for unknown

  def genres_of(book)
    book.tags.filter_map { |tag| Genres[tag.name] }
  end

  def period_range
    start = Time.zone.local(year)
    start...start.next_year
  end

  # Questions still waiting to be revealed are only for their author and the
  # club's admins.
  def revealed_questions
    reads.flat_map(&:discussion_questions).select(&:revealed?)
  end

  # The most frequent item, when it comes up more than once and nothing ties it.
  def leader(items)
    top, second = rank(items).first(2)
    top if top && top.count > 1 && top.count > second&.count.to_i
  end

  # Ranked items, most frequent first (ties keep first-seen order).
  def rank(items)
    items.tally.sort_by.with_index { |(_, count), index| [ -count, index ] }
      .map { |item, count| Ranked.new(item: item, count: count) }
  end
end
