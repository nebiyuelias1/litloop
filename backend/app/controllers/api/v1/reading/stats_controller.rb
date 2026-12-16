module Api
  module V1
    module Reading
      # GET /api/v1/reading/stats?time_zone=Europe/Berlin: see ReadingStats.
      # Days are counted in `time_zone` (an IANA name), else the app's zone.
      class StatsController < BaseController
        def show
          zone = Time.find_zone(params[:time_zone].presence) || Time.zone
          render json: ReadingStats.new(current_api_user, zone: zone)
        end
      end
    end
  end
end
