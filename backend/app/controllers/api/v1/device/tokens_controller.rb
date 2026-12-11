module Api
  module V1
    module Device
      # POST /api/v1/device/token: the e-reader polls until the member has
      # approved it at /link, then receives its access token, once. Errors
      # follow RFC 8628 §3.5 (400 with authorization_pending, slow_down,
      # access_denied, expired_token; invalid_grant for unknown codes).
      class TokensController < BaseController
        rate_limit_auth to: 60, within: 1.minute, only: :create, with: -> { api_rate_limited }

        MESSAGES = {
          authorization_pending: "Waiting for the code to be approved.",
          slow_down: "Polling too often. Wait longer between requests.",
          access_denied: "Linking was denied.",
          expired_token: "The code expired. Start linking again.",
          invalid_grant: "Unknown or already used device code."
        }.freeze

        def create
          response.headers["Cache-Control"] = "no-store"
          device_code = params.require(:device_code)
          pairing = DevicePairing.find_by_device_code(device_code)
          return token_error(:invalid_grant) unless pairing

          result, raw_token = pairing.poll!
          return token_error(result) unless result == :issued

          render json: { access_token: raw_token, token_type: "Bearer", scope: "reading_sync" }
        end

        private

        def token_error(code)
          render_api_error(:bad_request, code.to_s, MESSAGES.fetch(code), **(code == :slow_down ? { interval: DevicePairing::POLL_INTERVAL } : {}))
        end
      end
    end
  end
end
