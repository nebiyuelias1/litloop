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
end
