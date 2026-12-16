module BookLookup
  SEARCH_CACHE_TTL = 10.minutes
  # Search runs as the user types: show what has arrived rather than wait
  # for the slowest provider (Open Library can take several seconds).
  SEARCH_DEADLINE = 2.5

  def self.find(title:, author: nil)
    Finder.new(title:, author:, max_candidates: 1).find&.first
  end

  def self.find_many(title:, author: nil)
    Finder.new(title:, author:, max_candidates: 10).find
  end

  # Free-text search across every provider, one combined result per book.
  # Cached briefly: search runs as the user types, and providers have quotas.
  def self.search(query, limit: 10)
    query = query.to_s.squish
    return [] if query.blank?

    cache_key = [ "book_lookup/search/v1", query.downcase, limit ]
    cached = Rails.cache.read(cache_key)
    return cached if cached

    finder = Finder.new(query:, max_candidates: limit, deadline: SEARCH_DEADLINE)
    results = finder.find || []
    # Don't pin a partial answer: the slow provider gets another chance next time.
    Rails.cache.write(cache_key, results, expires_in: SEARCH_CACHE_TTL) if finder.complete?
    results
  end
end
