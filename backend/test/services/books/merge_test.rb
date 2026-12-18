require "test_helper"

class Books::MergeTest < ActiveSupport::TestCase
  setup do
    Book.rebuild_search_index # fixtures skip the FTS callbacks; merging updates and deletes books
    @survivor = books(:one)
    @duplicate = books(:two)
    @duplicate.update!(description: "A much longer description that should win by default.", page_count: 210)
  end

  def merge(**options)
    Books::Merge.new(survivor: @survivor, duplicate: @duplicate, user: users(:one), **options).call
  end

  test "moves reviews, club reads, poll options and tags, then deletes the duplicate" do
    review = reviews(:two)
    read = BookRead.where(book_id: @duplicate.id).first
    poll_option = PollOption.where(book_id: @duplicate.id).first

    merge

    assert_not Book.exists?(@duplicate.id)
    assert_equal @survivor.id, review.reload.book_id
    assert_equal @survivor.id, read.reload.book_id if read
    assert_equal @survivor.id, poll_option.reload.book_id if poll_option
    assert_equal %w[Fiction Non-Fiction], @survivor.reload.tags.pluck(:name).sort
    assert_equal Review.where(book_id: @survivor.id, parent_id: nil).count, @survivor.reviews_count
  end

  test "keeps one rating per user, the most recent" do
    old = Rating.create!(user: users(:three), book: @survivor, score: 2, updated_at: 2.days.ago)
    Rating.create!(user: users(:three), book: @duplicate, score: 5, updated_at: 1.hour.ago)

    merge

    assert_equal 1, Rating.where(user: users(:three), book_id: @survivor.id).count
    assert_equal 5, old.reload.score
  end

  test "derives genres from both books' categories, keeping the ones picked by hand" do
    BookTag.delete_all
    @survivor.update!(source_categories: [ "History" ])
    @duplicate.update!(source_categories: [ "Law" ])

    merge

    assert_equal %w[History Law], @survivor.reload.source_categories
    assert_equal %w[History Law], @survivor.tags.pluck(:name).sort
  end

  test "a genre picked by hand on either book stays picked by hand" do
    BookTag.delete_all
    @survivor.update!(source_categories: [ "History" ])
    BookTag.create!(book: @duplicate, tag: Tag.find_by!(name: "History"))

    merge

    assert_equal [ [ "History", "manual" ] ], @survivor.book_tags.joins(:tag).pluck("tags.name", "book_tags.source")
  end

  test "genres picked by hand on one book replace the other's automatic ones" do
    { @survivor => @duplicate, @duplicate => @survivor }.each do |picked, automatic|
      Book.transaction do
        BookTag.delete_all
        automatic.update!(source_categories: [ "Business" ])
        picked.update!(source_categories: [ "Law" ])
        picked.book_tags.reload.sole.update!(tag: Tag.find_or_create_by!(name: "Poetry"))

        merge

        @survivor.update!(source_categories: [ "History" ])
        assert_equal [ [ "Poetry", "manual" ] ], @survivor.book_tags.reload.joins(:tag).pluck("tags.name", "book_tags.source")
        raise ActiveRecord::Rollback
      end
      [ @survivor, @duplicate ].each(&:reload)
    end
  end

  test "a genre removed by hand from the duplicate stays removed" do
    BookTag.delete_all
    @duplicate.update!(source_categories: [ "Law" ])
    @duplicate.update!(tag_ids: [])

    merge

    assert_empty @survivor.reload.tags
  end

  test "the cap on categories leaves room for the duplicate's" do
    BookTag.delete_all
    @survivor.update!(source_categories: Array.new(150) { |i| "Place #{i}" })
    @duplicate.update!(source_categories: [ "Law", "Criminal law" ])

    merge

    assert_equal 150, @survivor.reload.source_categories.size
    assert_equal [ "Law" ], @survivor.tags.pluck(:name)
  end

  test "keeps the same tag only once" do
    BookTag.create!(book: @duplicate, tag: tags(:one))
    assert_nothing_raised { merge }
    assert_equal 1, @survivor.book_tags.where(tag: tags(:one)).count
  end

  test "applies picked values and sensible defaults for the rest" do
    merge(picks: { "title" => @duplicate.id.to_s })

    @survivor.reload
    assert_equal "Sample Book Two", @survivor.title
    assert_equal "A much longer description that should win by default.", @survivor.description
    assert_equal 210, @survivor.page_count # blank on the survivor, so the filled value is kept
    assert_equal "Author One", @survivor.author
  end

  test "keeps the author's country when only the duplicate has one" do
    @duplicate.update!(country_of_origin: "NG")
    merge
    assert_equal "NG", @survivor.reload.country_of_origin
  end

  test "records the merge so old links can redirect" do
    merge

    record = BookMerge.find_by!(merged_book_id: @duplicate.id)
    assert_equal @survivor.id, record.survivor_id
    assert_equal "Sample Book Two", record.merged_book_snapshot["title"]
    assert_equal users(:one), record.merged_by
    assert_equal @survivor.id, BookMerge.survivor_id_for(@duplicate.id)
  end

  test "other pending pairs with the duplicate move to the survivor" do
    third = books(:three)
    low, high = [ @duplicate.id, third.id ].minmax
    BookDuplicateCandidate.create!(book_id: low, duplicate_id: high, score: 0.9)
    BookDuplicateCandidate.create!(book_id: @survivor.id, duplicate_id: @duplicate.id, score: 0.95)

    merge

    moved = BookDuplicateCandidate.sole
    assert_equal [ @survivor.id, third.id ].minmax, [ moved.book_id, moved.duplicate_id ]
  end

  test "a pair dismissed as different books stays dismissed on the survivor" do
    third = books(:three)
    reviewed_at = 2.days.ago.change(usec: 0)
    BookDuplicateCandidate.create!(book_id: @duplicate.id, duplicate_id: third.id, score: 0.85,
                                   status: "dismissed", reviewed_by: users(:two), reviewed_at: reviewed_at)

    merge

    moved = BookDuplicateCandidate.sole
    assert_equal [ @survivor.id, third.id ].minmax, [ moved.book_id, moved.duplicate_id ]
    assert_equal "dismissed", moved.status
    assert_equal users(:two), moved.reviewed_by
    assert_equal reviewed_at, moved.reviewed_at

    # The next scan, even one that would pair these books again, leaves it dismissed.
    Books::DuplicateScanner.new(threshold: 0.0).call
    assert_equal [ "dismissed" ], BookDuplicateCandidate.where(book_id: moved.book_id, duplicate_id: moved.duplicate_id).pluck(:status)
  end

  test "a dismissal wins over a pending pair with the same book" do
    third = books(:three)
    BookDuplicateCandidate.create!(book_id: @duplicate.id, duplicate_id: third.id, score: 0.85,
                                   status: "dismissed", reviewed_by: users(:two), reviewed_at: 1.day.ago)
    pending = BookDuplicateCandidate.create!(book_id: @survivor.id, duplicate_id: third.id, score: 0.9)

    merge

    assert_equal pending, BookDuplicateCandidate.sole
    assert_equal "dismissed", pending.reload.status
    assert_equal users(:two), pending.reviewed_by
  end

  test "keeps the author over the Unknown Author placeholder" do
    @survivor.update!(author: Book::UNKNOWN_AUTHOR)
    merge
    assert_equal "Author Two", @survivor.reload.author
  end

  test "keeps the duplicate's country when the kept author has none" do
    @survivor.update!(author: "ሐዲስ አለማየሁ")
    @duplicate.update!(author: "Haddis Alemayehu")
    @duplicate.authors.sole.update!(country_code: "ET")

    merge

    assert_equal [ "ሐዲስ አለማየሁ" ], @survivor.reload.authors.map(&:name)
    assert_equal [ "ET" ], @survivor.country_codes
  end

  test "picking the duplicate's author keeps its links, hand-made ones too" do
    @survivor.update!(author: "Someone")
    @duplicate.update!(author: "al-Ṭayyib Ṣāliḥ, Tayeb Salih", country_of_origin: "SD")
    tayeb = Author.create!(name: "Tayeb Salih")
    @duplicate.update!(author_ids: [ tayeb.id ])

    merge(picks: { "author" => @duplicate.id.to_s })

    assert_equal "al-Ṭayyib Ṣāliḥ, Tayeb Salih", @survivor.reload.author
    assert_equal [ tayeb ], @survivor.authors.to_a
    assert_equal [ "SD" ], @survivor.country_codes
    assert_equal [ tayeb.id ], BookMerge.find_by!(merged_book_id: @duplicate.id).merged_book_snapshot["author_ids"]
  end

  test "hand-made links beat links derived from the same author text" do
    [ @survivor, @duplicate ].each { |book| book.update!(author: "al-Ṭayyib Ṣāliḥ, Tayeb Salih") }
    tayeb = Author.create!(name: "Tayeb Salih")
    @duplicate.update!(author_ids: [ tayeb.id ])

    merge

    assert_equal [ tayeb ], @survivor.reload.authors.to_a
  end
end
