module Admin
  # Review queue for likely-duplicate books: compare a pair side by side,
  # choose which values to keep, then merge them or mark them as different books.
  class BookDuplicateCandidatesController < Admin::ApplicationController
    LIKELY_SCORE = 0.92
    PER_PAGE = 50
    TABS = %w[pending dismissed merged].freeze

    helper_method :likely?

    before_action :set_candidate, only: %i[show merge dismiss]
    before_action :require_pending, only: %i[merge dismiss]

    def index
      @tab = TABS.include?(params[:status]) ? params[:status] : "pending"
      @counts = BookDuplicateCandidate.group(:status).count.merge("merged" => BookMerge.count)
      @page_number = [ params[:page].to_i, 1 ].max

      scope = case @tab
      when "pending" then BookDuplicateCandidate.pending.includes(:book, :duplicate).order(score: :desc, id: :asc)
      when "dismissed" then BookDuplicateCandidate.where(status: "dismissed").includes(:book, :duplicate, :reviewed_by).order(reviewed_at: :desc)
      when "merged" then BookMerge.includes(:merged_by).order(created_at: :desc)
      end
      @records = scope.offset((@page_number - 1) * PER_PAGE).limit(PER_PAGE + 1).to_a
      @next_page = @records.size > PER_PAGE
      @records = @records.first(PER_PAGE)
      @survivors = Book.where(id: @records.map(&:survivor_id)).index_by(&:id) if @tab == "merged"
    end

    def show
      @survivor = if params[:keep].present?
        @candidate.books.find { |book| book.id.to_s == params[:keep] }
      end
      @survivor ||= Books::Merge.default_survivor(*@candidate.books)
      @other = (@candidate.books - [ @survivor ]).first
      @picks = Books::Merge.default_picks(@survivor, @other)
      @reference_counts = @candidate.books.index_with { |book| Books::Merge.reference_count(book) }
      @next_candidate = next_pending
    end

    def merge
      survivor = @candidate.books.find { |book| book.id.to_s == params[:keep].to_s }
      return redirect_to(admin_book_duplicate_candidate_path(@candidate), alert: "Choose which book to keep.") unless survivor

      duplicate = (@candidate.books - [ survivor ]).first
      picks = params[:picks]&.permit(*Books::Merge::FIELDS).to_h
      Books::Merge.new(survivor:, duplicate:, picks:, user: current_user).call

      # Look up the next pair afterwards: the merge deletes or re-points pairs involving the duplicate.
      redirect_to after_review_path(next_pending),
        notice: "Merged “#{duplicate.title}” (##{duplicate.id}) into “#{survivor.title}” (##{survivor.id})."
    end

    def dismiss
      @candidate.dismiss!(current_user)
      redirect_to after_review_path(next_pending), notice: "Marked ##{@candidate.book_id} and ##{@candidate.duplicate_id} as different books."
    end

    def scan
      FindDuplicateBooksJob.perform_later
      redirect_to admin_book_duplicate_candidates_path,
        notice: "Scanning the catalogue for duplicates. Refresh in a minute to see new pairs."
    end

    private

    def likely?(candidate)
      candidate.score >= LIKELY_SCORE
    end

    def set_candidate
      @candidate = BookDuplicateCandidate.includes(:book, :duplicate).find_by(id: params[:id])
      return if @candidate

      # Merging deletes the merged book's pairs, so a stale tab lands back on the queue.
      redirect_to admin_book_duplicate_candidates_path, alert: "That pair was already resolved."
    end

    def require_pending
      return if @candidate.status == "pending"

      redirect_to admin_book_duplicate_candidate_path(@candidate), alert: "That pair was already reviewed."
    end

    # The next pair in queue order after this one, so review flows without returning to the list.
    def next_pending
      BookDuplicateCandidate.pending
        .where.not(id: @candidate.id)
        .where("score < :score OR (score = :score AND id > :id)", score: @candidate.score, id: @candidate.id)
        .order(score: :desc, id: :asc)
        .first
    end

    def after_review_path(next_candidate)
      next_candidate ? admin_book_duplicate_candidate_path(next_candidate) : admin_book_duplicate_candidates_path
    end
  end
end
