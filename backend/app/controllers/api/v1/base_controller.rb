module Api
  module V1
    # JSON endpoints for devices (KOReader). No session, cookies or CSRF:
    # ActionController::API. Every error renders as
    #   { "error": "<snake_case_code>", "message": "<for people>" }
    class BaseController < ActionController::API
      include AuthRateLimited

      # Read params as sent: no copy nested under a key named after the controller.
      wrap_parameters false

      # Bodies larger than this are refused before they are parsed.
      class_attribute :max_body_size, default: 256.kilobytes

      before_action :refuse_large_bodies

      rescue_from ActionDispatch::Http::Parameters::ParseError do
        render_api_error(:bad_request, "invalid_json", "The request body is not valid JSON.")
      end
      rescue_from ActionController::ParameterMissing do |error|
        render_api_error(:bad_request, "invalid_request", "Missing parameter: #{error.param}.")
      end
      rescue_from ActiveRecord::RecordNotFound do
        render_api_error(:not_found, "not_found", "Not found.")
      end

      private

      def render_api_error(status, code, message = nil, **extra)
        render json: { error: code, message: message, **extra }.compact, status: status
      end

      def api_rate_limited
        render_api_error(:too_many_requests, "rate_limited", "Too many requests. Try again in a few minutes.")
      end

      def refuse_large_bodies
        return unless request.content_length.to_i > max_body_size

        render_api_error(:content_too_large, "payload_too_large", "The request body is larger than #{max_body_size / 1.kilobyte} KB.")
      end
    end
  end
end
