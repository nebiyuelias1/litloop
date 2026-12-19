# frozen_string_literal: true

# Which genres clubs read, across every club: the numbers behind the admin's
# Club genres page. Counts what a club has read once per club, however many
# sessions it took, so a book two clubs read counts twice. Past sessions only.
class ClubGenreReport
  ClubRow = Data.define(:club, :books_count, :genres, :without_genre_count)

  def initialize(now: Time.current)
    @now = now
  end

  # Genre => reads, most first. A book can have several genres, so these add
  # up to more than reads_count.
  def genres
    @genres ||= tally(reads)
  end

  def reads_count = reads.size

  def with_genre_count
    reads.count { |_, book_id| genres_by_book.key?(book_id) }
  end

  # Clubs that have read something, busiest first.
  def clubs
    @clubs ||= begin
      names = BookClub.where(id: reads.map(&:first)).index_by(&:id)
      reads.group_by(&:first).map do |club_id, club_reads|
        ClubRow.new(club: names.fetch(club_id), books_count: club_reads.size, genres: tally(club_reads),
          without_genre_count: club_reads.count { |_, book_id| !genres_by_book.key?(book_id) })
      end.sort_by { |row| [ -row.books_count, row.club.id ] }
    end
  end

  # Books to tag by hand, the ones most clubs read first. Not those an admin
  # left without a genre on purpose, like the genres: tasks.
  def books_without_genre
    counts = reads.map(&:last).reject { |book_id| genres_by_book.key?(book_id) }.tally
    Book.where(id: counts.keys, genres_curated: false).sort_by { |book| [ -counts[book.id], book.id ] }
  end

  private

  # [club id, book id], once each.
  def reads
    @reads ||= BookRead.where(meetup_time: ...@now).where.not(book_id: nil).distinct.pluck(:book_club_id, :book_id)
  end

  def genres_by_book
    @genres_by_book ||= BookTag.joins(:tag).where(book_id: reads.map(&:last).uniq, tags: { name: Genres::NAMES })
      .pluck(:book_id, "tags.name").group_by(&:first).transform_values { |rows| rows.map(&:last) }
  end

  def tally(some_reads)
    some_reads.flat_map { |_, book_id| genres_by_book.fetch(book_id, []) }.tally.sort_by { |name, count| [ -count, name ] }.to_h
  end
end
