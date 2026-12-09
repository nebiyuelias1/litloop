# Place suggestions for the meetup location field. Proxied through the server
# so the Google Maps API key never reaches the browser.
class PlacesController < ApplicationController
  before_action :authenticate_user!
  # Each request is a billed Google call; this is generous for typing but
  # stops a script from running up the bill.
  rate_limit to: 60, within: 1.minute, by: -> { current_user.id },
    with: -> { render json: [], status: :too_many_requests }

  def search
    results = PlaceSearch::GooglePlaces.new.search(params[:query])

    render json: results.map { |result|
      { place_id: result.place_id, name: result.name, address: result.address }
    }
  end
end
