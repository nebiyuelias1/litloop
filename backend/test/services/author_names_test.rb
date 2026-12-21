require "test_helper"

class AuthorNamesTest < ActiveSupport::TestCase
  test "splits co-authors on &, and, and እና" do
    assert_equal [ "ዮናስ ተፈራ", "ሰላም ብርሃኑ" ], AuthorNames.parse("ዮናስ ተፈራ እና ሰላም ብርሃኑ")
    assert_equal [ "እንግ. ተዎድሮስ ደመከ", "ድር አንዷለም አባተ" ], AuthorNames.parse("እንግ. ተዎድሮስ ደመከ & ድር አንዷለም አባተ")
    assert_equal [ "Neil Gaiman", "Terry Pratchett" ], AuthorNames.parse("Neil Gaiman and Terry Pratchett")
  end

  test "never splits on commas" do
    assert_equal [ "Gabor Maté, MD" ], AuthorNames.parse("Gabor Maté, MD")
    assert_equal [ "al-Ṭayyib Ṣāliḥ, Tayeb Salih" ], AuthorNames.parse("al-Ṭayyib Ṣāliḥ, Tayeb Salih")
  end

  test "decodes entities, squishes, and drops duplicates and the unknown author" do
    assert_equal [ "Bill O'Reilly" ], AuthorNames.parse("  Bill  O&#39;Reilly ")
    assert_equal [ "A Person" ], AuthorNames.parse("A Person and a person")
    assert_equal [ "Ampersand&Name" ], AuthorNames.parse("Ampersand&Name")
    assert_empty AuthorNames.parse(Book::UNKNOWN_AUTHOR)
    assert_empty AuthorNames.parse(nil)
  end

  test "joined names split again" do
    names = [ "Neil Gaiman", "Terry Pratchett" ]
    assert_equal names, AuthorNames.parse(AuthorNames.join(names))
    assert_equal "", AuthorNames.join(nil)
  end

  test "tells a spelling fix from another person" do
    assert AuthorNames.respelled?("Chinua Acheb", "Chinua Achebe")
    assert AuthorNames.respelled?("Gabor Mate", "Gabor Maté")
    assert_not AuthorNames.respelled?("Ali Saad", "Ali Said Omar")
    assert_not AuthorNames.respelled?("Haddis Alemayehu", "Wole Soyinka")
    assert_not AuthorNames.respelled?("Li", "Lu")
  end

  test "co-authors from both search providers become separate people" do
    names = [ "Neil Gaiman", "Terry Pratchett" ]
    google = BookLookup::Providers::GoogleBooks.new(title: "Good Omens", max_candidates: 1)
      .send(:build_result, { "volumeInfo" => { "title" => "Good Omens", "authors" => names } })
    open_library = BookLookup::Providers::OpenLibrary.new(title: "Good Omens", max_candidates: 1)
      .send(:build_result, { "title" => "Good Omens", "author_name" => names })

    [ google, open_library ].each { |result| assert_equal names, AuthorNames.parse(result.author) }
  end
end
