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
end
