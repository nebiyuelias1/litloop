require "test_helper"

class LibraryTagsTest < ActionDispatch::IntegrationTest
  test "the filter leaves out tags no book has" do
    Tag.create!(name: "Drama")

    get library_path

    assert_select "a[href=?]", library_path(tag: "Fiction"), text: "Fiction"
    assert_select "a[href=?]", library_path(tag: "Drama"), 0
  end
end
