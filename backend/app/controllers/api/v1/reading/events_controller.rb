module Api
  module V1
    module Reading
      # POST /api/v1/reading/events: up to 100 progress events from a device.
      # Responds { accepted, duplicates, rejected: [{ index, client_id, error }] }.
      class EventsController < BaseController
        self.max_body_size = 512.kilobytes

        def create
          events = params[:events]
          unless events.is_a?(Array)
            return render_api_error(:unprocessable_content, "invalid_events", "`events` must be an array.")
          end
          if events.size > ReadingSync::IngestEvents::MAX_EVENTS
            return render_api_error(:unprocessable_content, "too_many_events",
              "Send at most #{ReadingSync::IngestEvents::MAX_EVENTS} events per request.")
          end

          result = ReadingSync::IngestEvents.new(user: current_api_user, api_token: current_api_token, events: events).call
          render json: result.to_h
        end
      end
    end
  end
end
