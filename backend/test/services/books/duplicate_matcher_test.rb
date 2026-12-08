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

  test "volume numbers come from volume words or a numeral ending the title" do
    assert_equal [ "3" ], M.volume_numbers("ኅብረ ብዕር ፫")
    assert_equal [ "2" ], M.volume_numbers("የአእምሮ ጉዳይ 2 (አስተሳሰብን የመግራት ሕክምና)")
    assert_equal [ "1" ], M.volume_numbers("ራኤል(1)")
    assert_equal [ "2" ], M.volume_numbers("ያልተዘመረላቸው (ቅጽ.2)")
    assert_equal [ "1" ], M.volume_numbers("አዶልፍ ሒትለርና የናዚ ፓርቲ 1889-1933 [ቅፅ አንድ]")
    assert_equal [ "3" ], M.volume_numbers("Commemoration of the Eucharist - Part III")
    assert_equal [ "2" ], M.volume_numbers("ሕይወት በመንግሥቱ ቤተ-መንግስት ቁ.2")
  end

  test "ordinary words, years and series positions aren't volume numbers" do
    assert_empty M.volume_numbers("I, Robot")
    assert_empty M.volume_numbers("One Hundred Years of Solitude")
    assert_empty M.volume_numbers("The First Circle")
    assert_empty M.volume_numbers("25 የስኬት ቁልፎች")
    assert_empty M.volume_numbers("ፊታውራሪ ሀብተጊዮርጊስ (አባመላ) 1844-1919")
    assert_empty M.volume_numbers("A Game of Thrones (A Song of Ice and Fire, Book 1)")
    assert_empty M.volume_numbers("አዳምና ሌሎች መንፈሳዊ ታሪኮች (የልጆች መጻሕፍት ቁ ፩)")
    assert_empty M.volume_numbers("1st to Die (Women's Murder Club, #1)")
  end

  test "series numbers come from a series note" do
    assert_equal [ "1" ], M.series_numbers("A Game of Thrones (A Song of Ice and Fire, Book 1)")
    assert_equal [ "1" ], M.series_numbers("1st to Die (Women's Murder Club, #1)")
    assert_equal [ "1" ], M.series_numbers("አዳምና ሌሎች መንፈሳዊ ታሪኮች (የልጆች መጻሕፍት ቁ ፩)")
    assert_empty M.series_numbers("ደሬሳ (ቅጽ 1)")
  end

  test "an edition listing its series position still matches one that doesn't" do
    assert_operator score({ title: "A Game of Thrones (A Song of Ice and Fire, Book 1)", author: "George R. R. Martin" },
                          { title: "A Game of Thrones", author: "George R. R. Martin" }), :>=, 0.92
  end

  test "books told apart only by their series numbers don't match" do
    assert_operator score({ title: "ከደንቢያ - ጎንደር እስከ ዋሽንግተን ዲሲ (ከደንቢያ - ጎንደር እስከ ዋሽንግተን ዲሲ, #1)", author: "ሀ" },
                          { title: "ከደንቢያ - ጎንደር እስከ ዋሽንግተን ዲሲ (ከደንቢያ - ጎንደር እስከ ዋሽንግተን ዲሲ, #2)", author: "ሀ" }), :<, Books::DuplicateScanner::THRESHOLD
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

  test "a shared main title alone isn't an exact match" do
    heir = book(title: "Star Wars: Heir to the Empire", author: "Timothy Zahn")
    rising = book(title: "Star Wars: Dark Force Rising", author: "Timothy Zahn")
    match = M.new.match(heir, rising, same_work: true)
    assert_operator match.score, :<=, M::WEAK_EVIDENCE_CEILING
    assert_includes match.reasons, "Main title 100%, full titles differ"
  end

  test "an edition with a subtitle still matches one without" do
    assert_equal 1.0, score({ title: "Oromay: A Novel", author: "Baalu Girma" }, { title: "Oromay", author: "Baalu Girma" })
  end

  test "metadata bonuses don't lift an unknown-author match past the ceiling" do
    shared = { title: "Oromay", publisher: "Mega", published_at: Date.new(1983, 1, 1), page_count: 200 }
    match = M.new.match(book(**shared, author: Book::UNKNOWN_AUTHOR), book(**shared, author: "Baalu Girma"))
    assert_equal M::WEAK_EVIDENCE_CEILING, match.score
    assert_includes match.reasons, "Same publisher"
  end
end
