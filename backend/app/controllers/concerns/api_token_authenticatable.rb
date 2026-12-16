# Bearer-token sign-in for the device API (KOReader reading sync). Only
# Api::V1::BaseController subclasses include it: the rest of the app signs in
# with the Devise session, so a device token can never reach account actions.
module ApiTokenAuthenticatable
  extend ActiveSupport::Concern

  included do
    include ActionController::HttpAuthentication::Token::ControllerMethods
    class_attribute :required_api_token_scope, default: "reading_sync"
    before_action :authenticate_api_token!
  end

  attr_reader :current_api_token, :current_api_user

  private

  def authenticate_api_token!
    token = authenticate_with_http_token { |raw, _options| ApiToken.authenticate(raw) }
    unless token && token.scope == required_api_token_scope
      response.headers["WWW-Authenticate"] = %(Bearer realm="LitLoop", error="invalid_token")
      return render_api_error(:unauthorized, "invalid_token", "Missing, revoked or unknown access token.")
    end

    token.touch_last_used!
    @current_api_token = token
    @current_api_user = token.user
  end
end
