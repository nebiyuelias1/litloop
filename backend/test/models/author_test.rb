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
end
