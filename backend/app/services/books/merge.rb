module Books
  # Folds `duplicate` into `survivor`: copies the chosen field values, moves
  # every review, rating, club read, poll option and tag over, records a
  # BookMerge (audit + redirect), then deletes the duplicate. All or nothing.
  class Merge
    FIELDS = %w[title author description cover_image published_at publisher isbn
                language page_count title_en title_romanized author_romanized
                country_of_origin source source_url].freeze

    # The book to keep by default: the one more people already point at, then the older one.
    def self.default_survivor(a, b)
      [ a, b ].max_by { |book| [ reference_count(book), -book.id ] }
    end

    def self.reference_count(book)
      book.reviews.count + book.ratings.count + book.book_reads.count + PollOption.where(book_id: book.id).count
    end

    # { field => book } whose value the merge form pre-selects for each field.
    def self.default_picks(survivor, duplicate)
      FIELDS.index_with { |field| default_pick(field, survivor, duplicate) }
    end

    def self.default_pick(field, survivor, duplicate)
      mine, theirs = survivor.public_send(field), duplicate.public_send(field)
      return survivor if theirs.blank? || mine == theirs
      return duplicate if mine.blank?

      case field
      when "author"
        survivor.author_unknown? && !duplicate.author_unknown? ? duplicate : survivor
      when "description"
        theirs.length > mine.length ? duplicate : survivor
      when "isbn"
        !DuplicateMatcher.valid_isbn(mine) && DuplicateMatcher.valid_isbn(theirs) ? duplicate : survivor
      when "published_at"
        # Year-only imports are stored as January 1st; a full date is more precise.
        placeholder = ->(date) { date.month == 1 && date.day == 1 }
        placeholder.(mine) && !placeholder.(theirs) ? duplicate : survivor
      when "cover_image"
        thumbnail = ->(url) { url.match?(Book::MEREB_THUMBNAIL) }
        thumbnail.(mine) && !thumbnail.(theirs) ? duplicate : survivor
      else
        survivor
      end
    end

    attr_reader :survivor, :duplicate

    # picks: { field => book id } choosing whose value each field keeps.
    # Unlisted fields fall back to default_picks.
    def initialize(survivor:, duplicate:, picks: {}, user: nil)
      raise ArgumentError, "cannot merge a book into itself" if survivor.id == duplicate.id

      @survivor = survivor
      @duplicate = duplicate
      @picks = picks.to_h.stringify_keys.slice(*FIELDS)
      @user = user
    end

    def call
      Book.transaction do
        # Snapshot and combine the books as they are now, not as the request
        # loaded them. SQLite transactions take the write lock up front, so
        # nothing else can change them before this commits.
        survivor.reload
        duplicate.reload
        BookMerge.create!(
          survivor_id: survivor.id,
          merged_book_id: duplicate.id,
          merged_book_snapshot: duplicate.attributes,
          survivor_before: survivor.attributes,
          merged_by: @user
        )

        survivor.assign_attributes(chosen_attributes)
        survivor.enrichment = merged_enrichment
        survivor.enriched_at = [ survivor.enriched_at, duplicate.enriched_at ].compact.max
        survivor.save!

        move_associations
        move_duplicate_candidates

        # Reload so dependent: :destroy sees the now-empty associations.
        Book.find(duplicate.id).destroy!
        refresh_counters
      end
      survivor
    end

    private

    def chosen_attributes
      defaults = self.class.default_picks(survivor, duplicate)
      FIELDS.to_h do |field|
        source = case @picks[field].to_s
        when duplicate.id.to_s then duplicate
        when survivor.id.to_s then survivor
        else defaults[field]
        end
        [ field, source.public_send(field) ]
      end
    end

    def merged_enrichment
      mine, theirs = survivor.enrichment, duplicate.enrichment
      return mine.presence || theirs unless mine.is_a?(Hash) && theirs.is_a?(Hash)

      theirs.deep_merge(mine) # the survivor's values win on conflicts
    end

    # update_all skips callbacks on purpose: re-pointing a club read must not
    # bump its calendar sequence and re-send invites.
    def move_associations
      Review.where(book_id: duplicate.id).update_all(book_id: survivor.id)
      BookRead.where(book_id: duplicate.id).update_all(book_id: survivor.id)
      PollOption.where(book_id: duplicate.id).update_all(book_id: survivor.id)

      # One rating per user per book: if someone rated both, keep their latest score.
      survivor_ratings = Rating.where(book_id: survivor.id).index_by(&:user_id)
      Rating.where(book_id: duplicate.id).find_each do |rating|
        existing = survivor_ratings[rating.user_id]
        if existing.nil?
          rating.update_columns(book_id: survivor.id)
        else
          existing.update_columns(score: rating.score, updated_at: rating.updated_at) if rating.updated_at > existing.updated_at
          rating.delete
        end
      end

      # book_tags is unique per (book, tag), so only move tags the survivor lacks.
      survivor_tag_ids = BookTag.where(book_id: survivor.id).select(:tag_id)
      BookTag.where(book_id: duplicate.id).where.not(tag_id: survivor_tag_ids).update_all(book_id: survivor.id)
      BookTag.where(book_id: duplicate.id).delete_all
    end

    # Pairs that involved the duplicate now involve the survivor, so a three-way
    # duplicate still surfaces after the first merge, and a pair an admin
    # dismissed as different books stays dismissed instead of being re-found by
    # the next scan.
    def move_duplicate_candidates
      BookDuplicateCandidate.involving(duplicate.id).find_each do |candidate|
        other_id = candidate.book_id == duplicate.id ? candidate.duplicate_id : candidate.book_id
        if other_id == survivor.id
          candidate.delete
          next
        end

        low, high = [ other_id, survivor.id ].minmax
        existing = BookDuplicateCandidate.find_by(book_id: low, duplicate_id: high)
        if existing.nil?
          candidate.update!(book_id: low, duplicate_id: high)
        else
          combine_candidates(existing, candidate)
          candidate.delete
        end
      end
    end

    # Both books were paired with the same third book. A dismissal is an admin's
    # decision and wins; between two pending pairs the stronger match wins.
    def combine_candidates(existing, moved)
      if existing.status == "pending" && moved.status == "dismissed"
        existing.update!(status: "dismissed", reviewed_by_id: moved.reviewed_by_id, reviewed_at: moved.reviewed_at)
      elsif existing.status == "pending" && moved.score > existing.score
        existing.update!(score: moved.score, reasons: moved.reasons)
      end
    end

    def refresh_counters
      scores = Rating.where(book_id: survivor.id)
      survivor.update_columns(
        reviews_count: Review.where(book_id: survivor.id, parent_id: nil).count,
        average_rating: scores.average(:score)&.round(1) || 0.0
      )
    end
  end
end
