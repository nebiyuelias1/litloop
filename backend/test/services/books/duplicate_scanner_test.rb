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
end
