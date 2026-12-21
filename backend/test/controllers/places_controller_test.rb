require "test_helper"

class PlacesControllerTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  test "requires sign in" do
    get places_search_url(format: :json, query: "Tomoca")
    assert_response :unauthorized
  end

  test "returns place suggestions as JSON" do
    sign_in users(:one)
    result = PlaceSearch::GooglePlaces::Result.new(place_id: "ChIJabc123", name: "Tomoca Coffee", address: "Wawel St, Addis Ababa")
    fake_search = Object.new
    fake_search.define_singleton_method(:search) { |query| query == "Tomoca" ? [ result ] : [] }

    PlaceSearch::GooglePlaces.stub(:new, fake_search) do
      get places_search_url(format: :json, query: "Tomoca")
    end

    assert_response :success
    assert_equal [ { "place_id" => "ChIJabc123", "name" => "Tomoca Coffee", "address" => "Wawel St, Addis Ababa" } ], response.parsed_body
  end
end
