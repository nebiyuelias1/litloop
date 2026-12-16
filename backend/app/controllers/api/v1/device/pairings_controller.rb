module Api
  module V1
    module Device
      # POST /api/v1/device/pairings: an e-reader starts linking (see
      # DevicePairing). No sign-in; limited per IP.
      class PairingsController < BaseController
        rate_limit_auth to: 10, within: 10.minutes, with: -> { api_rate_limited }

        def create
          pairing, device_code = DevicePairing.start!(device_name: params[:device_name])

          response.headers["Cache-Control"] = "no-store"
          render json: {
            device_code: device_code,
            user_code: pairing.formatted_user_code,
            verification_url: link_device_url,
            verification_url_complete: link_device_url(code: pairing.formatted_user_code),
            expires_in: DevicePairing::LIFETIME.to_i,
            interval: DevicePairing::POLL_INTERVAL
          }
        end
      end
    end
  end
end
