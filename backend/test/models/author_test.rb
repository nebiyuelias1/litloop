require "test_helper"

class AuthorTest < ActiveSupport::TestCase
  test "a new book is linked to its authors, in order, sharing existing ones" do
    first = Book.create!(title: "One", author: "Abebe Bekele እና Tigist Haile")
    second = Book.create!(title: "Two", author: "abebe  bekele")

    assert_equal [ "Abebe Bekele", "Tigist Haile" ], first.authors.map(&:name)
    assert_equal first.authors.first, second.authors.sole
  end

  test "changing the author string re-links; other edits keep hand-made links" do
    book = Book.create!(title: "One", author: "Abebe Bekele")
    extra = Author.create!(name: "Editor Person")
    book.authors << extra

    book.update!(title: "One, revised")
    assert_includes book.reload.authors, extra

    book.update!(author: "Tigist Haile")
    assert_equal [ "Tigist Haile" ], book.reload.authors.map(&:name)
  end

  test "country codes come from the authors, falling back to the legacy book column" do
    book = Book.create!(title: "Co-written", author: "Writer A and Writer B", country_of_origin: "ET")
    assert_equal [ "ET" ], book.country_codes

    book.authors.first.update!(country_code: "ng")
    book.authors.second.update!(country_code: "GH")
    assert_equal %w[NG GH], book.reload.country_codes
  end

  test "validates gender and country" do
    author = Author.new(name: "X", country_code: "Nigeria")
    assert_not author.valid?
    assert author.errors.of_kind?(:country_code, :inclusion)
    assert Author.new(name: "Y").gender_unknown?
  end

  test "absorb! moves books and facts onto the kept author" do
    keep = Author.create!(name: "Tayeb Salih")
    drop = Author.create!(name: "الطيب صالح", gender: :man, country_code: "SD")
    book = Book.create!(title: "Season of Migration", author: "Someone")
    book.authors << drop
    both = Book.create!(title: "Both", author: "Someone else")
    both.authors << keep
    both.authors << drop

    keep.absorb!(drop)

    assert_not Author.exists?(drop.id)
    assert keep.reload.gender_man?
    assert_equal "SD", keep.country_code
    assert_includes book.reload.authors, keep
    assert_equal 1, both.reload.authors.where(id: keep.id).count
    assert_not BookAuthor.exists?(author_id: drop.id)
  end

  test "a merged or renamed author is still found by the old spelling" do
    keep = Author.create!(name: "Tayeb Salih", country_code: "SD")
    drop = Author.create!(name: "الطيب صالح")
    keep.absorb!(drop)
    assert_equal keep, Book.create!(title: "Season", author: "الطيب صالح").authors.sole

    keep.update!(name: "al-Tayyib Salih")
    assert_equal keep, Author.for_name("tayeb salih")
    assert_equal keep, Author.for_name("الطيب صالح")

    other = Author.create!(name: "Tayeb Salih")
    assert_equal other, Author.for_name("Tayeb Salih"), "a real author's name beats an alias"
  end

  test "authors merged twice are still found by every spelling" do
    a, b, c = %w[Aaaaa Bbbbb Ccccc].map { |name| Author.create!(name: name) }
    b.absorb!(a)
    c.absorb!(b)
    assert_equal [ c, c ], [ Author.for_name("Aaaaa"), Author.for_name("Bbbbb") ]
  end

  test "fixing a typo keeps the author's facts" do
    book = Book.create!(title: "Things Fall Apart", author: "Chinua Acheb")
    author = book.authors.sole
    author.update!(gender: :man, country_code: "NG")

    book.update!(author: "Chinua Achebe")

    assert_equal author, book.reload.authors.sole
    assert_equal "Chinua Achebe", author.reload.name
    assert_equal [ "NG" ], book.country_codes
  end

  test "a typo fix leaves an author other books still use" do
    book = Book.create!(title: "One", author: "Chinua Acheb")
    Book.create!(title: "Two", author: "Chinua Acheb")
    book.update!(author: "Chinua Achebe")
    assert_equal [ "Chinua Acheb", "Chinua Achebe" ], Author.where("name LIKE 'Chinua%'").order(:name).pluck(:name)
  end

  test "a different author doesn't inherit the old one's facts or country" do
    book = Book.create!(title: "Aké", author: "Haddis Alemayehu", country_of_origin: "ET")
    book.update!(author: "Wole Soyinka")
    assert_nil book.reload.country_of_origin
    assert_empty book.country_codes

    book.update!(author: "Haddis Alemayehu", country_of_origin: "ET")
    assert_equal [ "ET" ], book.reload.country_codes

    book.update!(author: "Haddis Alemayehu & Someone Else")
    assert_equal [ "ET" ], book.reload.country_codes, "adding a co-author keeps the country"
  end

  test "for_name returns an author someone else creates at the same moment" do
    race = lambda do |*|
      Author.create!(name: "Same Moment")
      Author.create!(name: "same  moment") # fails the uniqueness validation
    end

    Author.stub(:find_or_create_by!, race) do
      assert_equal "Same Moment", Author.for_name("Same Moment").name
    end
  end

  test "for_name still raises other validation errors" do
    assert_raises(ActiveRecord::RecordInvalid) { Author.for_name("") }
  end

  test "linking authors is all or nothing" do
    book = Book.create!(title: "Co-written", author: "Old Author")
    old = book.authors.sole

    assert_raises(ActiveRecord::NotNullViolation) do
      book.link_authors([ Author.create!(name: "First"), Author.new ])
    end

    assert_equal [ old ], book.reload.authors.to_a
  end
end
