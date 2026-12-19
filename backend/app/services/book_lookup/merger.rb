module BookLookup
  # Folds results from several providers into one result per book.
  #
  # Providers return the same work more than once (Google Books lists separate
  # editions; Open Library and Google Books overlap), so results that
  # Books::DuplicateMatcher scores as the same work are grouped, each group is
  # combined field by field, and the groups are ranked by reciprocal rank
  # fusion: a book several providers rank highly comes first.
  class Merger
    SAME_WORK_SCORE = 0.92
    # Standard RRF constant: damps the gap between rank 1 and rank 2.
    RANK_CONSTANT = 60

    Ranked = Struct.new(:result, :provider_index, :rank, :profile, keyword_init: true)

    # results_by_provider: one array of BookLookup::Result per provider, in the
    # order the providers are trusted (earlier wins ties on titles, covers...).
    def initialize(results_by_provider, matcher: Books::DuplicateMatcher.new)
      @results_by_provider = results_by_provider
      @matcher = matcher
    end

    def call
      groups.map { |members| [ merge(members), fusion_score(members) ] }
        .sort_by.with_index { |(_, score), index| [ -score, index ] }
        .map(&:first)
    end

    private

    def groups
      ranked = @results_by_provider.each_with_index.flat_map do |results, provider_index|
        Array(results).select { |r| r.title.present? }.each_with_index.map do |result, rank|
          Ranked.new(result:, provider_index:, rank:, profile: @matcher.profile(Book.new(lookup_attributes(result))))
        end
      end

      # Visit results best-rank first, alternating providers, so each group is
      # anchored on its most relevant member.
      ranked.sort_by { |r| [ r.rank, r.provider_index ] }.each_with_object([]) do |item, groups|
        group = groups.find { |members| members.any? { |member| same_work?(member, item) } }
        group ? group << item : groups << [ item ]
      end
    end

    def same_work?(a, b)
      @matcher.match(a.profile, b.profile, same_work: true).score >= SAME_WORK_SCORE
    end

    def fusion_score(members)
      # Count each provider once, at its best rank, so a provider listing five
      # editions of one book doesn't outvote the others.
      members.group_by(&:provider_index).values.sum do |from_provider|
        1.0 / (RANK_CONSTANT + from_provider.map(&:rank).min + 1)
      end
    end

    def merge(members)
      # Trust order: the most relevant result first, then provider order.
      members = members.sort_by { |m| [ m.rank, m.provider_index ] }
      results = members.map(&:result)
      first = ->(field) { results.map(&field).find(&:present?) }

      BookLookup::Result.new(
        title: results.first.title,
        author: first.(:author),
        description: results.map(&:description).compact_blank.max_by(&:length),
        cover_image: first.(:cover_image),
        isbn: results.map(&:isbn).find { |isbn| Books::DuplicateMatcher.valid_isbn(isbn) } || first.(:isbn),
        publisher: first.(:publisher),
        published_at: earliest_date(results.map(&:published_at).compact),
        page_count: median(results.map(&:page_count).select { |count| count.to_i.positive? }),
        language: first.(:language),
        # All of them: Genres weighs how many categories agree.
        categories: results.flat_map { |r| Array(r.categories) }.uniq.presence,
        source: results.first.source,
        source_url: results.first.source_url,
        confidence: results.first.confidence,
        candidates: nil,
        sources: results.map { |r| { source: r.source, source_url: r.source_url } }.uniq
      )
    end

    # The earliest year is the work's first publication. Within that year, a
    # full date beats the January 1st that year-only sources store.
    def earliest_date(dates)
      return if dates.empty?

      year = dates.map(&:year).min
      in_year = dates.select { |date| date.year == year }
      in_year.find { |date| !(date.month == 1 && date.day == 1) } || in_year.first
    end

    def median(values)
      return if values.empty?

      values.sort[values.size / 2]
    end

    def lookup_attributes(result)
      { title: result.title, author: result.author, isbn: result.isbn, publisher: result.publisher,
        published_at: result.published_at, page_count: result.page_count, language: result.language }
    end
  end
end
