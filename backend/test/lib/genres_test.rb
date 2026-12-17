require "test_helper"

class GenresTest < ActiveSupport::TestCase
  test "maps each source's own wording to the same genre" do
    {
      "Literature and Fiction" => "Fiction",                     # HahuBooks
      "Books|Fiction and Fantasy|Fiction" => "Fiction",          # Mereb
      "ልብወለድ" => "Fiction",
      "SELF-HELP / Personal Growth / General" => "Self-Help",    # Google Books
      "Self Help Books" => "Self-Help",
      "Spritual" => "Religion & Spirituality",                   # sic, in the catalogue CSV
      "Juvenile Fiction" => "Children's",
      "ኢስላማዊ ሥነልቦና" => "Religion & Spirituality"
    }.each { |category, genre| assert_equal genre, Genres.for([ category ]).first, category }
  end

  test "a specific genre doesn't also count as the general one inside its name" do
    assert_equal [ "Science Fiction & Fantasy" ], Genres.for([ "Science fiction" ])
    assert_equal [ "Historical Fiction" ], Genres.for([ "Books|Fiction and Fantasy|Historical Fiction" ])
    assert_equal [ "Biography & Memoir" ], Genres.for([ "የግል የሕይወት ታሪክ" ])
    assert_equal [ "Politics & Society" ], Genres.for([ "Political Science" ])
  end

  test "a broad shelf gives way to the narrower one after it" do
    assert_equal [ "Self-Help" ], Genres.for([ "Books|Psychology, Philosophy and Counseling|Self Help" ])
  end

  test "awards, bestseller lists and formats are not genres" do
    assert_empty Genres.for([ "Hugo Award Winner", "New York Times bestseller", "Large type books", "nyt:trade-fiction-paperback=2021-11-07" ])
    assert_empty Genres.for([ "Uncategorized", "Foreign", "Texts" ])
    assert_empty Genres.for(nil)
  end

  test "a novel isn't filed under its topics" do
    assert_equal [ "Historical Fiction" ],
      Genres.for([ "historical fiction", "Fiction", "History", "Politics and government", "Fiction, historical", "War" ])
  end

  test "one stray fiction subject doesn't make a history book fiction" do
    assert_equal [ "History", "Science & Technology" ],
      Genres.for([ "World history", "Civilization, history", "History", "Science", "Life sciences, science", "Comics & graphic novels, adaptations" ])
  end

  test "a novel with a film adaptation isn't drama, but a play is" do
    assert_equal [ "Fiction" ], Genres.for([ "Fiction", "English fiction", "Drama" ])
    assert_equal [ "Drama" ], Genres.for([ "Drama", "English drama", "Plays", "Fiction" ])
  end

  test "a single mention in a long list is ignored" do
    subjects = [ "Fiction", "Literary fiction", "Romance" ] + Array.new(20) { |i| "Place #{i}" }
    assert_equal [ "Fiction" ], Genres.for(subjects)
    assert_equal [ "Romance" ], Genres.for(subjects.first(3))
  end

  test "keeps the best supported genres, three at most" do
    assert_equal [ "Psychology", "Self-Help" ],
      Genres.for([ "Psychology", "Psychology / Social", "Self-help", "Self-help / Success", "Business" ])
    assert_equal 3, Genres.for([ "History", "Law", "Business", "Health" ]).size
  end

  test "one stray fiction subject doesn't outvote several nonfiction genres" do
    assert_equal [ "History", "Politics & Society", "Business" ],
      Genres.for([ "History", "Politics", "Economics", "Comics & graphic novels" ])
    assert_equal [ "Biography & Memoir", "History" ], Genres.for([ "Biography", "History", "Short stories" ])
    assert_equal [ "History" ], Genres.for([ "History", "History", "Detective romance short stories" ])
  end

  test "nonfiction wins on total votes, fiction on a tie" do
    assert_equal [ "History", "Law", "Business" ], Genres.for([ "Fiction", "Fiction, English", "History", "Law", "Business" ])
    assert_equal [ "Fiction" ], Genres.for([ "Fiction", "Fiction, English", "History", "Law" ])
  end

  test "extra whitespace doesn't change the genre" do
    [ "Fiction and Fantasy", "Fiction and Fantasy ", "Fiction  and Fantasy\n", " Books|Fiction and Fantasy ",
      "Books|Fiction and Fantasy |Contemporary", "Books | Fiction and Fantasy | Contemporary" ].each do |category|
      assert_equal [ "Fiction" ], Genres.for([ category ]), category.inspect
    end
    assert_equal [ "History" ], Genres.for([ "Hugo Award Winner\nHistory" ])
  end

  test "a nonfiction label counts against fiction, however it is written" do
    [ "Nonfiction", "Non-Fiction", "Non Fiction", "Non–Fiction", "Literature and Non Fiction" ].each do |label|
      assert_empty Genres.for([ label ]), label
      assert_equal [ "Biography & Memoir" ], Genres.for([ label, "Memoir", "Short Stories" ]), label
    end
  end

  test "categories joined with | vote one by one" do
    assert_equal [ "Religion & Spirituality" ], Genres.for([ "Religion|History|Christianity|Philosophy|Biography|Christian|Nonfiction" ])
    assert_equal [ "Science & Technology", "History", "Biography & Memoir" ],
      Genres.for([ "Nonfiction|Science|Book Club|History|Biography|Audiobook|Medicine" ])
    assert_equal [ "Biography & Memoir" ], Genres.for([ "Humor|Nonfiction|Audiobook|Essays|Memoir|Short Stories|Comedy" ])
  end

  test "a broad shelf counts when the narrower one isn't a genre" do
    assert_equal [ "Fiction" ], Genres.for([ "Books|Fiction and Fantasy|Contemporary" ])
    assert_equal [ "Psychology", "Philosophy" ], Genres.for([ "Books|Psychology, Philosophy and Counseling|Foreign" ])
  end

  test "an award doesn't hide the genres next to it" do
    assert_equal [ "Fiction" ], Genres.for([ "Award-winning fiction" ])
    assert_equal [ "History" ], Genres.for([ "Award winning|History" ])
    assert_equal [ "History" ], Genres.for([ "Books|Hugo Award|History" ])
    [ "Hugo Award Winner / History", "New York Times bestseller / History", "nyt:trade-fiction-paperback=2021-11-07 / History" ].each do |category|
      assert_equal [ "History" ], Genres.for([ category ]), category
    end
  end

  test "names and longer words that contain a genre word don't count" do
    [ "Churchill, Winston, 1874-1965", "Succession", "Juvenile delinquency", "Medici, House of", "Cook, James, 1728-1779" ].each do |subject|
      assert_empty Genres.for([ subject ]), subject
    end
    assert_equal [ "Business" ], Genres.for([ "one of the most successful business books ever" ])
  end

  test "maps Amharic plurals and spelling variants" do
    {
      "ግጥሞች" => "Poetry", "ልብ ወለዶች" => "Fiction", "ልቦለዶች" => "Fiction", "አጭር ልብ ወለድ" => "Short Stories",
      "ታሪካዊ ልቦለድ" => "Historical Fiction", "ግለ ታሪክ" => "Biography & Memoir", "ህግ" => "Law", "ሕጎች" => "Law",
      "ሀይማኖት" => "Religion & Spirituality", "ሳይኮሎጂ" => "Psychology", "ታሪክ" => "History"
    }.each { |category, genre| assert_equal [ genre ], Genres.for([ category ]), category }
  end

  test "single mentions alone say nothing in a long list" do
    places = Array.new(16) { |i| "Place #{i}" }
    assert_empty Genres.for([ "History", "Law" ] + places)
    assert_equal [ "History" ], Genres.for([ "History", "World history", "Law" ] + places)
    # The same with or without a Fiction subject.
    assert_empty Genres.for([ "Romance" ] + places)
    assert_equal [ "Fiction" ], Genres.for([ "Romance", "Fiction" ] + places)
  end

  test "recognises historical fiction in other wordings" do
    assert_equal [ "Historical Fiction" ], Genres.for([ "Historical novel" ])
    [ "Fiction / Romance / Historical / General", "Fiction, romance, historical", "Historical romance" ].each do |category|
      assert_equal [ "Historical Fiction", "Romance" ], Genres.for([ category ]), category
    end
  end

  test "every genre has a unique key and name and maps from its own name" do
    assert_equal Genres::ALL.size, Genres::ALL.map(&:key).uniq.size
    assert_equal Genres::ALL.size, Genres::NAMES.uniq.size
    Genres::NAMES.each { |name| assert_includes Genres.for([ name ]), name }
  end

  test "every genre is named in every language" do
    I18n.available_locales.each do |locale|
      assert_empty Genres::ALL.reject { |genre| I18n.exists?("genres.#{genre.key}", locale) }, locale
    end
    Genres::ALL.each { |genre| assert_equal genre.name, I18n.t("genres.#{genre.key}", locale: :en) }
  end
end
