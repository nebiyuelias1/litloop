require "test_helper"

class Books::DuplicateMatcherTest < ActiveSupport::TestCase
  M = Books::DuplicateMatcher

  def book(**attrs)
    Book.new(title: "Untitled", author: "Someone", **attrs)
  end

  def score(a, b)
    M.new.match(book(**a), book(**b)).score
  end

  test "normalize folds Ethiopic homophones, punctuation and Latin diacritics" do
    assert_equal M.normalize("ሀሳብ አለም ጸሀይ"), M.normalize("ሐሳብ ዓለም ፀሓይ።")
    assert_equal "lamtke a test", M.normalize("lamtké: a test!")
  end

  test "volume numbers read Ethiopic numerals as digits" do
    assert_equal [ "2" ], M.volume_numbers("ቅጽ ፪")
    assert_equal [ "12" ], M.volume_numbers("ክፍል ፲፪")
    assert_equal [ "2" ], M.volume_numbers("Volume 02")
  end

  test "valid_isbn checks the checksum and converts ISBN-10 to 13" do
    assert_equal "9780306406157", M.valid_isbn("978-0-306-40615-7")
    assert_equal "9780306406157", M.valid_isbn("0-306-40615-2")
    assert_nil M.valid_isbn("978-0-306-40615-8")
    assert_nil M.valid_isbn("Mega Publishing Enterprise")
  end

  test "the same book spelled with different letters scores as likely" do
    assert_operator score({ title: "ፍቅር እስከ መቃብር", author: "ሐዲስ ዓለማየሁ" },
                          { title: "ፍቅር እስከ መቃብር።", author: "ሀዲስ አለማየሁ" }), :>=, 0.92
  end

  test "romanized titles match across differently entered records" do
    assert_operator score({ title: "ለምትኬ", title_romanized: "lamtké", author: "ደረጀ ለማ ደገፉ" },
                          { title: "Lamtke", author: "ደረጀ ለማ" }), :>=, 0.8
  end

  test "different volumes of a series fall below the review threshold" do
    assert_operator score({ title: "ፍቅር እስከ መቃብር ቅጽ ፩", author: "ሐዲስ ዓለማየሁ" },
                          { title: "ፍቅር እስከ መቃብር ቅጽ 2", author: "ሐዲስ ዓለማየሁ" }), :<, Books::DuplicateScanner::THRESHOLD
  end

  test "different books by the same author fall below the review threshold" do
    assert_operator score({ title: "ኦሮማይ", author: "በዓሉ ግርማ" },
                          { title: "ከአድማስ ባሻገር", author: "በዓሉ ግርማ" }), :<, Books::DuplicateScanner::THRESHOLD
  end

  test "titles differing by a whole word fall below the review threshold" do
    assert_operator score({ title: "Sample Book One", author: "Author One" },
                          { title: "Sample Book Two", author: "Author Two" }), :<, Books::DuplicateScanner::THRESHOLD
    assert_operator score({ title: "ፍቅር እስከ መቃብር ክፍል አንድ", author: "ሐዲስ ዓለማየሁ" },
                          { title: "ፍቅር እስከ መቃብር ክፍል ሁለት", author: "ሐዲስ ዓለማየሁ" }), :<, Books::DuplicateScanner::THRESHOLD
  end

  test "spacing differences inside a title still match" do
    assert_operator score({ title: "ፍቅር እስከመቃብር", author: "ሐዲስ ዓለማየሁ" },
                          { title: "ፍቅር እስከ መቃብር", author: "ሐዲስ ዓለማየሁ" }), :>=, 0.92
  end

  test "an unknown author never reaches likely on title alone" do
    value = score({ title: "ኦሮማይ", author: Book::UNKNOWN_AUTHOR }, { title: "ኦሮማይ", author: "በዓሉ ግርማ" })
    assert_operator value, :>=, Books::DuplicateScanner::THRESHOLD
    assert_operator value, :<, Admin::BookDuplicateCandidatesController::LIKELY_SCORE
  end

  test "a shared valid ISBN is a match, a publisher name in the isbn column is not" do
    assert_equal 1.0, score({ title: "A", isbn: "9780306406157" }, { title: "Completely different", isbn: "0306406152" })
    assert_operator score({ title: "ኦሮማይ", author: "በዓሉ ግርማ", isbn: "Kuraz" },
                          { title: "ከአድማስ ባሻገር", author: "በዓሉ ግርማ", isbn: "Kuraz" }), :<, Books::DuplicateScanner::THRESHOLD
  end

  test "titles only in different scripts score zero instead of crashing" do
    match = M.new.match(book(title: "ፍቅር እስከ መቃብር", author: "Haddis Alemayehu"), book(title: "Love Unto Crypt", author: "Haddis Alemayehu"))
    assert_operator match.score, :<, Books::DuplicateScanner::THRESHOLD
    assert_includes match.reasons, "Titles are in different scripts"
  end

  test "same_work ignores edition differences" do
    a = book(title: "Oromay", author: "Baalu Girma", isbn: "9780306406157", page_count: 200)
    b = book(title: "Oromay", author: "Baalu Girma", isbn: "9781861972712", page_count: 330)
    assert_operator M.new.match(a, b).score, :<, Books::DuplicateScanner::THRESHOLD
    assert_equal 1.0, M.new.match(a, b, same_work: true).score
  end

  test "same_work ignores a language mismatch" do
    a = book(title: "Fikir Eske Mekabir", author: "Haddis Alemayehu", language: "am")
    b = book(title: "Fikir Eske Mekabir", author: "Haddis Alemayehu", language: "en")
    assert_includes M.new.match(a, b).reasons, "Languages differ (am vs en)"
    assert_equal 1.0, M.new.match(a, b, same_work: true).score
  end
end
