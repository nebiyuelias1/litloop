# frozen_string_literal: true

# A club's year in review, as an ordered list of story slides built from
# ClubStats. Slides without data are left out, so a quiet year gets a short
# story rather than empty cards.
class ClubWrapped
  MIN_SESSIONS = 2

  Slide = Struct.new(:kind, :data, keyword_init: true)

  attr_reader :club, :year, :stats

  def initialize(club, year, viewer: nil, now: Time.current)
    @club = club
    @year = year
    @stats = ClubStats.new(club, year: year, viewer: viewer, now: now)
  end

  # The year whose Wrapped the club page promotes: December shows this year,
  # January still shows last year; nil the rest of the time.
  def self.season_year(now = Time.current)
    case now.month
    when 12 then now.year
    when 1 then now.year - 1
    end
  end

  def available?
    stats.sessions_count >= MIN_SESSIONS
  end

  # The same check as #available? in one COUNT query, for the club page banner.
  def self.available?(club, year, now: Time.current)
    start = Time.zone.local(year)
    club.book_reads.where(meetup_time: start...[ start.next_year, now ].min).count >= MIN_SESSIONS
  end

  def slides
    @slides ||= [
      slide(:intro, {}),
      slide(:totals, totals),
      slide(:lengths, stats.book_lengths),
      slide(:countries, countries),
      slide(:timeline, stats.timeline),
      slide(:authors, authors),
      slide(:loved, stats.most_loved_book),
      slide(:genres, genres),
      slide(:polls, polls),
      slide(:near_miss, near_miss),
      slide(:busiest, stats.busiest_session),
      slide(:people, people),
      slide(:rhythm, rhythm),
      slide(:summary, summary)
    ].compact
  end

  # [value, label key] rows for the summary card and share image.
  def summary
    rows = [ [ stats.sessions_count, :meetups ] ]
    rows << [ stats.books.size, :books ] if stats.books.any? # a year can be all book swaps
    rows << [ stats.pages[:total], :pages ] if stats.pages
    rows << [ stats.countries.countries.size, :countries ] if stats.countries.any?
    rows << [ stats.polls[:count], :polls ] if stats.polls
    rows
  end

  private

  def slide(kind, data)
    Slide.new(kind: kind, data: data) if data
  end

  def totals
    { sessions: stats.sessions_count, books: stats.books.size, pages: stats.pages&.dig(:total), shelf: stats.books }
  end

  def countries
    return unless stats.countries.any?

    {
      countries: stats.countries.countries,
      regions: stats.countries.regions.size,
      new: stats.new_countries || [],
      route: route
    }
  end

  # Country codes in the order the club first read them, for the map's
  # travel lines.
  def route
    codes = stats.reads.flat_map { |read| read.book&.country_codes || [] }.compact.uniq
    codes.select { |code| WorldMapPaths.marker_position(code) }
  end

  def authors
    genders = stats.author_genders
    known = genders.except("unknown")
    return if known.empty?

    { genders: genders, total: genders.values.sum, top: stats.most_read_author }
  end

  # Left out unless at least two books, and half of the year's, have a genre:
  # a pie of fewer would say little about the club.
  def genres
    unknown = stats.books_without_genre.size
    known = stats.books.size - unknown
    return if known < 2 || known < unknown

    first, second = stats.genre_slices
    tied = second&.genres&.one? && second.share == first.share
    { slices: stats.genre_slices, top: (first unless tied), unknown: unknown }
  end

  def polls
    return unless (summary = stats.polls)

    draw = stats.poll_outcomes.find { |outcome| outcome.settled_by == :draw }
    summary.merge(draw: draw)
  end

  # The closest call: the runner-up with the most votes.
  def near_miss
    stats.near_misses.max_by { |outcome| outcome.runner_ups.first.votes }
  end

  def people
    return unless stats.people_visible?

    rsvpers = stats.top_rsvpers
    askers = stats.top_question_askers
    { rsvpers: rsvpers, askers: askers } if rsvpers.any? || askers.any?
  end

  def rhythm
    weekday = stats.favorite_weekday
    spot = stats.favorite_location
    gap = stats.usual_gap
    daily = stats.pages_per_day
    { weekday: weekday, spot: spot, gap: gap, daily: daily } if weekday || spot || gap || daily
  end
end
