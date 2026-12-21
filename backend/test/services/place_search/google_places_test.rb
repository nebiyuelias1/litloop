require "test_helper"

class PlaceSearch::GooglePlacesTest < ActiveSupport::TestCase
  class FakeResponse
    attr_reader :body, :code

    def initialize(body, success: true, code: "200")
      @body = body
      @success = success
      @code = code
    end

    def is_a?(klass)
      return @success if klass == Net::HTTPSuccess

      super
    end
  end

  def stub_http(response, &block)
    requests = []
    fake_http = Object.new
    fake_http.define_singleton_method(:request) { |req| requests << req; response }
    Net::HTTP.stub(:start, ->(*_args, **_kw, &blk) { blk.call(fake_http) }) { block.call(requests) }
  end

  test "maps autocomplete suggestions to places" do
    payload = {
      "suggestions" => [
        {
          "placePrediction" => {
            "placeId" => "ChIJabc123",
            "text" => { "text" => "Tomoca Coffee, Wawel St, Addis Ababa, Ethiopia" },
            "structuredFormat" => {
              "mainText" => { "text" => "Tomoca Coffee" },
              "secondaryText" => { "text" => "Wawel St, Addis Ababa, Ethiopia" }
            }
          }
        },
        { "queryPrediction" => { "text" => { "text" => "tomoca near me" } } }
      ]
    }

    stub_http(FakeResponse.new(payload.to_json)) do |requests|
      results = PlaceSearch::GooglePlaces.new(api_key: "test-key").search("  tomoca  ", language: :am)

      assert_equal 1, results.size
      assert_equal "ChIJabc123", results.first.place_id
      assert_equal "Tomoca Coffee", results.first.name
      assert_equal "Wawel St, Addis Ababa, Ethiopia", results.first.address

      request = requests.first
      assert_equal "test-key", request["X-Goog-Api-Key"]
      assert_equal({ "input" => "tomoca", "languageCode" => "am" }, JSON.parse(request.body))
    end
  end

  test "skips the request without an API key or with a short query" do
    Net::HTTP.stub(:start, ->(*) { flunk "should not call Google" }) do
      assert_equal [], PlaceSearch::GooglePlaces.new(api_key: nil).search("Tomoca")
      assert_equal [], PlaceSearch::GooglePlaces.new(api_key: "test-key").search("to")
    end
  end

  test "returns no places when Google errors" do
    stub_http(FakeResponse.new("denied", success: false, code: "403")) do
      assert_equal [], PlaceSearch::GooglePlaces.new(api_key: "test-key").search("Tomoca")
    end
  end

  test "stops calling Google once the daily limit is reached" do
    calls = 0
    fake_http = Object.new
    fake_http.define_singleton_method(:request) { |_req| calls += 1; FakeResponse.new({ "suggestions" => [] }.to_json) }

    Rails.stub(:cache, ActiveSupport::Cache::MemoryStore.new) do
      Net::HTTP.stub(:start, ->(*_args, **_kw, &blk) { blk.call(fake_http) }) do
        service = PlaceSearch::GooglePlaces.new(api_key: "test-key", daily_limit: 2)
        3.times { service.search("Tomoca") }
        assert_equal 2, calls

        travel 1.day do
          service.search("Tomoca")
          assert_equal 3, calls
        end
      end
    end
  end

  test "searches skipped by the open circuit don't use the daily budget" do
    open_circuit = Object.new
    open_circuit.define_singleton_method(:run) { |fallback, &_block| fallback.call(nil) }
    cache = ActiveSupport::Cache::MemoryStore.new

    Rails.stub(:cache, cache) do
      service = PlaceSearch::GooglePlaces.new(api_key: "test-key", daily_limit: 2)
      service.stub(:stoplight, open_circuit) do
        3.times { assert_equal [], service.search("Tomoca") }
      end

      assert_nil cache.read("place_search/google_places/requests/#{Time.now.utc.to_date.iso8601}")
    end
  end
end
