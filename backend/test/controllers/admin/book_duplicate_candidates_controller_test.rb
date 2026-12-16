require "test_helper"

class Admin::BookDuplicateCandidatesControllerTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers
  include ActiveJob::TestHelper

  setup do
    Book.rebuild_search_index # fixtures skip the FTS callbacks; merging updates and deletes books
    @book = books(:one)
    @duplicate = books(:two)
    @candidate = BookDuplicateCandidate.create!(book: @book, duplicate: @duplicate, score: 0.95, reasons: [ "Title 97%" ])
    sign_in users(:one)
  end

  test "non-admins can't see the queue" do
    sign_out :user
    sign_in users(:two)
    get admin_book_duplicate_candidates_path
    assert_redirected_to root_path
  end

  test "lists pending pairs with their scores" do
    get admin_book_duplicate_candidates_path
    assert_response :success
    assert_select "td", text: /Sample Book Two/
    assert_select ".dedupe-score", text: "95%"
    assert_select "a.navigation__link", text: "Duplicate books"
  end

  test "shows both books side by side" do
    get admin_book_duplicate_candidate_path(@candidate)
    assert_response :success
    assert_select "input[type=radio][name=keep]", 2
    assert_select "input[type=radio][name='picks[title]']", 2
    assert_select "#linked-authors td", 2
  end

  test "merges using the chosen values and moves on" do
    post merge_admin_book_duplicate_candidate_path(@candidate),
      params: { keep: @book.id, picks: { title: @duplicate.id } }

    assert_redirected_to admin_book_duplicate_candidates_path
    assert_not Book.exists?(@duplicate.id)
    assert_equal "Sample Book Two", @book.reload.title
  end

  test "goes straight to the next pair after a review" do
    other = BookDuplicateCandidate.create!(book: @book, duplicate: books(:three), score: 0.85)
    post dismiss_admin_book_duplicate_candidate_path(@candidate)

    assert_redirected_to admin_book_duplicate_candidate_path(other)
    assert_equal "dismissed", @candidate.reload.status
    assert_equal users(:one), @candidate.reviewed_by
  end

  test "a resolved pair can't be merged" do
    @candidate.dismiss!(users(:one))
    post merge_admin_book_duplicate_candidate_path(@candidate), params: { keep: @book.id }
    assert Book.exists?(@duplicate.id)
  end

  # Runs `meanwhile` just before the action's transaction: another admin's
  # request committing at that moment.
  def interrupted_by(meanwhile, &request)
    transaction = BookDuplicateCandidate.method(:transaction)
    interrupted = false
    interrupting = lambda do |*args, **options, &block|
      unless interrupted
        interrupted = true
        meanwhile.call
      end
      transaction.call(*args, **options, &block)
    end
    BookDuplicateCandidate.stub(:transaction, interrupting, &request)
  end

  test "a pair dismissed by another admin mid-request isn't merged" do
    dismiss = -> { BookDuplicateCandidate.find(@candidate.id).dismiss!(users(:two)) }
    interrupted_by(dismiss) do
      post merge_admin_book_duplicate_candidate_path(@candidate), params: { keep: @book.id }
    end

    assert_redirected_to admin_book_duplicate_candidate_path(@candidate)
    assert Book.exists?(@duplicate.id)
    assert_equal users(:two), @candidate.reload.reviewed_by
  end

  test "a pair merged by another admin mid-request isn't dismissed" do
    merge = -> { Books::Merge.new(survivor: @book, duplicate: @duplicate, user: users(:two)).call }
    interrupted_by(merge) do
      post dismiss_admin_book_duplicate_candidate_path(@candidate)
    end

    assert_redirected_to admin_book_duplicate_candidate_path(@candidate)
    assert_not BookDuplicateCandidate.exists?(@candidate.id)
  end

  test "switching which book to keep keeps the chosen field values" do
    get admin_book_duplicate_candidate_path(@candidate, keep: @duplicate.id, picks: { title: @book.id })

    assert_select "input[name=keep][value='#{@duplicate.id}'][checked]"
    assert_select "input[name='picks[title]'][value='#{@book.id}'][checked]"
  end

  test "scan runs in the background" do
    assert_enqueued_with(job: FindDuplicateBooksJob) do
      post scan_admin_book_duplicate_candidates_path
    end
  end

  test "merged history lists past merges" do
    Books::Merge.new(survivor: @book, duplicate: @duplicate, user: users(:one)).call
    get admin_book_duplicate_candidates_path(status: "merged")
    assert_response :success
    assert_select "td", text: /Sample Book Two/
  end

  test "old links to a merged book redirect to the book that absorbed it" do
    Books::Merge.new(survivor: @book, duplicate: @duplicate).call
    get book_path(@duplicate.id)
    assert_redirected_to book_path(@book)
    assert_response :moved_permanently
  end
end
