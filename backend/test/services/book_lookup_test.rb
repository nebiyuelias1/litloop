require "test_helper"

class BookLookupTest < ActiveSupport::TestCase
  test "parses title and author separated by by" do
    result = BookLookup::Parser.parse("Dune BY Frank Herbert")

    assert_equal "Dune", result[:title]
    assert_equal "Frank Herbert", result[:author]
  end

  test "handles extra whitespace" do
    result = BookLookup::Parser.parse("  Dune   By   Frank Herbert  ")

    assert_equal "Dune", result[:title]
    assert_equal "Frank Herbert", result[:author]
  end

  test "handles by in book title" do
    result = BookLookup::Parser.parse("Living by the River By Florence Chuang")

    assert_equal "Living by the River", result[:title]
    assert_equal "Florence Chuang", result[:author]
  end

  test "returns nil author when delimiter missing" do
    result = BookLookup::Parser.parse("Dune")

    assert_equal "Dune", result[:title]
    assert_nil result[:author]
  end

  test "find returns the best combined result across providers" do
    google = BookLookup::Result.new(title: "Dune", author: "Frank Herbert", source: "google_books", description: "Short.")
    open_library = BookLookup::Result.new(title: "Dune", author: "Frank Herbert", source: "open_library", description: "A much longer description.")
    google_provider = Minitest::Mock.new.expect(:search, [ google ])
    open_library_provider = Minitest::Mock.new.expect(:search, [ open_library ])

    BookLookup::Providers::GoogleBooks.stub(:new, google_provider) do
      BookLookup::Providers::OpenLibrary.stub(:new, open_library_provider) do
        result = BookLookup.find(title: "Dune", author: "Frank Herbert")
        assert_equal "Dune", result.title
        assert_equal "A much longer description.", result.description
        assert_equal %w[google_books open_library], result.sources.map { |s| s[:source] }
      end
    end

    google_provider.verify
    open_library_provider.verify
  end

  test "search doesn't cache an answer missing a failed provider" do
    google = BookLookup::Result.new(title: "Oromay", author: "Baalu Girma", source: "google_books")
    cache = ActiveSupport::Cache::MemoryStore.new

    Rails.stub(:cache, cache) do
      BookLookup::Providers::GoogleBooks.stub(:new, ->(**) { Struct.new(:search).new([ google ]) }) do
        BookLookup::Providers::OpenLibrary.stub(:new, ->(**) { Struct.new(:search).new(nil) }) do
          assert_equal [ "Oromay" ], BookLookup.search("oromay").map(&:title)
        end
      end
      assert_nil cache.read([ "book_lookup/search/v1", "oromay", 10 ])

      BookLookup::Providers::GoogleBooks.stub(:new, ->(**) { Struct.new(:search).new([ google ]) }) do
        BookLookup::Providers::OpenLibrary.stub(:new, ->(**) { Struct.new(:search).new([]) }) do
          BookLookup.search("oromay")
        end
      end
      assert_equal [ "Oromay" ], cache.read([ "book_lookup/search/v1", "oromay", 10 ]).map(&:title)
    end
  end
end
