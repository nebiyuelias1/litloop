# frozen_string_literal: true

# What a club has read and how it reads, over all time or one calendar year:
# the numbers behind the Insights tab and the club Wrapped. Only past
# sessions count. Each section returns nil (or an empty list) when there's
# nothing to say, so views can skip it.
class ClubStats
  Ranked = Struct.new(:item, :count, keyword_init: true)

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
    known = books.filter_map(&:page_count).select(&:positive?) # imports store 0 for unknown
    return if known.empty?

    { total: known.sum, unknown_books: books.size - known.size }
  end

  # Language code => books, most first. Some imports stored the English name
  # ("English") instead of the code.
  def languages
    codes = I18n.t("languages", locale: :en).to_h { |code, name| [ name.downcase, code.to_s ] }
    rank(books.filter_map { |book| book.language.presence }.map { |value| codes.fetch(value.downcase, value) })
  end

  # Genre => books, most first. A book can have several genres, so these add
  # up to more than the books read.
  def genres
    @genres ||= rank(books.flat_map { |book| genres_of(book) })
  end

  def books_without_genre_count
    books.count { |book| genres_of(book).empty? }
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
