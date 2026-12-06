module Books
  # Scores likely-duplicate pairs across the catalogue and syncs them into
  # BookDuplicateCandidate for admin review. Pairs an admin dismissed stay
  # dismissed; pending pairs that no longer score high enough are removed.
  class DuplicateScanner
    THRESHOLD = 0.8
    # A word shared by this many books ("የ", "the") says nothing about duplicates.
    MAX_BLOCK_SIZE = 200

    Result = Struct.new(:created, :updated, :removed, keyword_init: true)

    def initialize(threshold: THRESHOLD, matcher: DuplicateMatcher.new)
      @threshold = threshold
      @matcher = matcher
    end

    def call
      matches = find_matches
      existing = BookDuplicateCandidate.all.index_by { |c| [ c.book_id, c.duplicate_id ] }
      created = updated = 0

      BookDuplicateCandidate.transaction do
        matches.each do |(book_id, duplicate_id), match|
          candidate = existing[[ book_id, duplicate_id ]]
          if candidate.nil?
            BookDuplicateCandidate.create!(book_id:, duplicate_id:, score: match.score, reasons: match.reasons)
            created += 1
          elsif candidate.status == "pending" && (candidate.score != match.score || candidate.reasons != match.reasons)
            candidate.update!(score: match.score, reasons: match.reasons)
            updated += 1
          end
        end

        stale = existing.values.select { |c| c.status == "pending" && !matches.key?([ c.book_id, c.duplicate_id ]) }
        BookDuplicateCandidate.where(id: stale.map(&:id)).delete_all
        Result.new(created:, updated:, removed: stale.size)
      end
    end

    # { [lower_id, higher_id] => Match } for every pair at or above the threshold.
    def find_matches
      profiles = Book.select(*DuplicateMatcher::FIELDS).map { |book| @matcher.profile(book) }

      blocks = Hash.new { |hash, key| hash[key] = [] }
      profiles.each { |profile| profile.block_keys.each { |key| blocks[key] << profile } }

      compared = Set.new
      matches = {}
      blocks.each_value do |group|
        next if group.size < 2 || group.size > MAX_BLOCK_SIZE

        group.combination(2) do |a, b|
          a, b = b, a if a.book.id > b.book.id
          pair = [ a.book.id, b.book.id ]
          next unless compared.add?(pair)

          match = @matcher.match(a, b)
          matches[pair] = match if match.score >= @threshold
        end
      end
      matches
    end
  end
end
