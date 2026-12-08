require "test_helper"

class Books::DuplicateScannerTest < ActiveSupport::TestCase
  setup do
    @a = Book.create!(title: "ፍቅር እስከ መቃብር", author: "ሐዲስ ዓለማየሁ")
    @b = Book.create!(title: "ፍቅር እስከ መቃብር።", author: "ሀዲስ አለማየሁ")
    @unrelated = Book.create!(title: "ኦሮማይ", author: "በዓሉ ግርማ")
  end

  test "queues matching pairs once, lower id first" do
    result = Books::DuplicateScanner.new.call
    assert_equal 1, result.created

    candidate = BookDuplicateCandidate.sole
    assert_equal [ @a.id, @b.id ], [ candidate.book_id, candidate.duplicate_id ]
    assert_equal "pending", candidate.status
    assert_includes candidate.reasons, "Title 100%"

    assert_equal 0, Books::DuplicateScanner.new.call.created
  end

  test "a dismissed pair stays dismissed on rescan" do
    Books::DuplicateScanner.new.call
    BookDuplicateCandidate.sole.dismiss!(users(:one))

    Books::DuplicateScanner.new.call
    assert_equal "dismissed", BookDuplicateCandidate.sole.status
  end

  test "pending pairs that stop matching are removed" do
    Books::DuplicateScanner.new.call
    @b.update!(title: "ከአድማስ ባሻገር")

    assert_equal 1, Books::DuplicateScanner.new.call.removed
    assert_empty BookDuplicateCandidate.all
  end

  test "a pair whose shared words are all in oversized blocks is still found" do
    it_a = Book.create!(title: "It", author: "Stephen King")
    it_b = Book.create!(title: "It", author: "Stephen King")
    Book.create!(title: "Carrie", author: "Stephen King")

    Books::DuplicateScanner.new(max_block_size: 2).call
    assert BookDuplicateCandidate.exists?(book_id: it_a.id, duplicate_id: it_b.id)
  end

  test "a pending pair blocking misses isn't removed while it still matches" do
    Books::DuplicateScanner.new.call
    candidate = BookDuplicateCandidate.sole

    Books::DuplicateScanner.new(max_block_size: 1).call
    assert_equal candidate, BookDuplicateCandidate.sole
  end

  # Scans, running `meanwhile` just before the scanner's transaction begins
  # (after scoring): an overlapping scan or a merge committing at that moment.
  def scan_interrupted_by(&meanwhile)
    transaction = BookDuplicateCandidate.method(:transaction)
    interrupted = false
    interrupting = lambda do |*args, **options, &block|
      unless interrupted
        interrupted = true
        meanwhile.call
      end
      transaction.call(*args, **options, &block)
    end
    BookDuplicateCandidate.stub(:transaction, interrupting) { Books::DuplicateScanner.new.call }
  end

  test "a pair another scan created in the meantime isn't inserted twice" do
    result = scan_interrupted_by { Books::DuplicateScanner.new.call }

    assert_equal 0, result.created
    assert_equal [ [ @a.id, @b.id ] ], BookDuplicateCandidate.pluck(:book_id, :duplicate_id)
  end

  test "a book deleted in the meantime is skipped" do
    c = Book.create!(title: "ፍቅር እስከ መቃብር", author: "ሐዲስ ዓለማየሁ")

    result = scan_interrupted_by { c.destroy! }

    assert_equal 1, result.created
    assert_equal [ [ @a.id, @b.id ] ], BookDuplicateCandidate.pluck(:book_id, :duplicate_id)
  end
end
