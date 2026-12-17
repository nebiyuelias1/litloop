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

  test "every genre has a unique key and name and maps from its own name" do
    assert_equal Genres::ALL.size, Genres::ALL.map(&:key).uniq.size
    assert_equal Genres::ALL.size, Genres::NAMES.uniq.size
    Genres::NAMES.each { |name| assert_includes Genres.for([ name ]), name }
  end
end
