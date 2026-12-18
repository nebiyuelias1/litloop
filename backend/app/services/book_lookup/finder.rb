module BookLookup
  # Asks every provider at once and folds their answers into one result per
  # book (BookLookup::Merger). A provider that fails or times out just
  # contributes nothing; each provider has its own circuit breaker.
  class Finder
    # In trust order: earlier providers win ties when results are combined.
    PROVIDERS = [
      BookLookup::Providers::GoogleBooks,
      BookLookup::Providers::OpenLibrary
    ].freeze

    # deadline: seconds to wait for providers; slower ones are left out of this
    # answer (see #complete?). nil waits for each provider's own timeouts.
    def initialize(title: nil, author: nil, query: nil, max_candidates: 5, providers: PROVIDERS, deadline: nil)
      @deadline = deadline
      @title = title
      @author = author
      @query = query
      @max_candidates = max_candidates
      @providers = providers
    end

    def find
      results = BookLookup::Merger.new(results_by_provider).call.first(@max_candidates)
      results.presence
    end

    # Every provider's results as they came, not grouped into books.
    def results
      results_by_provider.flatten
    end

    # False when a provider failed or missed the deadline, so the answer is partial.
    def complete?
      @complete
    end

    private

    def results_by_provider
      # Ask for a few extra per provider: grouping editions shrinks the list.
      per_provider = [ @max_candidates * 2, 10 ].max
      threads = @providers.map do |provider_class|
        Thread.new do
          Rails.application.executor.wrap do
            provider_class.new(title: @title, author: @author, query: @query, max_candidates: per_provider).search
          end
        rescue => e
          Rails.logger.error("BookLookup #{provider_class.name} error: #{e.class}: #{e.message}")
          nil
        end
      end

      give_up_at = @deadline && Process.clock_gettime(Process::CLOCK_MONOTONIC) + @deadline
      # Let the provider threads autoload constants while this thread waits on them.
      results = ActiveSupport::Dependencies.interlock.permit_concurrent_loads do
        threads.map do |thread|
          wait = give_up_at && [ give_up_at - Process.clock_gettime(Process::CLOCK_MONOTONIC), 0 ].max
          # A late provider keeps running until its own HTTP timeout; its answer is dropped.
          thread.join(wait) ? thread.value : nil
        end
      end
      @complete = results.none?(&:nil?)
      results.map { |r| r || [] }
    end
  end
end
