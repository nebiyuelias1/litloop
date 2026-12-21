# Place suggestions for the meetup location field. Proxied through the server
# so the Google Maps API key never reaches the browser.
class PlacesController < ApplicationController
  before_action :authenticate_user!
  # Each request is a billed Google call, and all users share one daily budget
  # (PlaceSearch::GooglePlaces::DEFAULT_DAILY_LIMIT). The per-minute limit stops
  # bursts; the per-day one keeps a single user from using up everyone's budget.
  # One search for a venue is usually 2-5 requests.
  rate_limit to: 20, within: 1.minute, by: -> { current_user.id }, name: "per-minute",
    with: -> { render json: [], status: :too_many_requests }
  rate_limit to: 40, within: 1.day, by: -> { current_user.id }, name: "per-day",
    with: -> { render json: [], status: :too_many_requests }

  def search
    results = PlaceSearch::GooglePlaces.new.search(params[:query])

    render json: results.map { |result|
      { place_id: result.place_id, name: result.name, address: result.address }
    }
  end
end
