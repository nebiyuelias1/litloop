require "test_helper"

class BookLookup::FinderTest < ActiveSupport::TestCase
  FakeProvider = Struct.new(:results, :error) do
    def search
      raise error if error

      results
    end
  end

  def provider_class(results = [], error: nil)
    instance = FakeProvider.new(results, error)
    Class.new { define_singleton_method(:new) { |**| instance } }
  end

  test "combines every provider's results" do
    a = provider_class([ BookLookup::Result.new(title: "Dune", author: "Frank Herbert", source: "a") ])
    b = provider_class([ BookLookup::Result.new(title: "Dune", author: "Frank Herbert", source: "b"),
                         BookLookup::Result.new(title: "Emma", author: "Jane Austen", source: "b") ])

    results = BookLookup::Finder.new(query: "dune", providers: [ a, b ]).find
    assert_equal [ "Dune", "Emma" ], results.map(&:title)
    assert_equal %w[a b], results.first.sources.map { |s| s[:source] }
  end

  test "a failing provider doesn't take down the others" do
    broken = provider_class(error: RuntimeError.new("boom"))
    working = provider_class([ BookLookup::Result.new(title: "Dune", author: "Frank Herbert", source: "ok") ])

    assert_equal [ "Dune" ], BookLookup::Finder.new(query: "dune", providers: [ broken, working ]).find.map(&:title)
  end

  test "nothing found returns nil" do
    assert_nil BookLookup::Finder.new(query: "zzz", providers: [ provider_class ]).find
  end

  test "a provider slower than the deadline is left out and the answer marked partial" do
    slow_instance = Object.new
    def slow_instance.search
      sleep 1
      [ BookLookup::Result.new(title: "Slow", author: "S", source: "slow") ]
    end
    slow = Class.new { define_singleton_method(:new) { |**| slow_instance } }
    fast = provider_class([ BookLookup::Result.new(title: "Dune", author: "Frank Herbert", source: "fast") ])

    finder = BookLookup::Finder.new(query: "dune", providers: [ slow, fast ], deadline: 0.2)
    assert_equal [ "Dune" ], finder.find.map(&:title)
    assert_not finder.complete?
  end

  test "a provider that fails marks the answer partial" do
    working = provider_class([ BookLookup::Result.new(title: "Dune", author: "Frank Herbert", source: "ok") ])

    [ provider_class(error: RuntimeError.new("boom")), provider_class(nil) ].each do |broken|
      finder = BookLookup::Finder.new(query: "dune", providers: [ broken, working ])
      assert_equal [ "Dune" ], finder.find.map(&:title)
      assert_not finder.complete?
    end
  end

  test "providers that answer, even with nothing, make the answer complete" do
    finder = BookLookup::Finder.new(query: "zzz", providers: [ provider_class, provider_class ])
    finder.find
    assert finder.complete?
  end
end
