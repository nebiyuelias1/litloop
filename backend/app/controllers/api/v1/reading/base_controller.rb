module Api
  module V1
    module Reading
      # Reading sync from a linked device: Bearer token with the
      # reading_sync scope (ApiTokenAuthenticatable).
      class BaseController < Api::V1::BaseController
        include ApiTokenAuthenticatable
      end
    end
  end
end
