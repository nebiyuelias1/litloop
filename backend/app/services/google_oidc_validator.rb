# frozen_string_literal: true

# Validates id_tokens from Google Sign-In: the web Google Identity Services
# button, Android Credential Manager and the iOS GoogleSignIn SDK all return
# the same kind of OIDC id_token.
# See https://developers.google.com/identity/gsi/web/guides/verify-google-id-token
class GoogleOidcValidator < OidcValidator
  # Google issues tokens with either form of the issuer.
  ISSUER = [ "https://accounts.google.com", "accounts.google.com" ].freeze
  JWKS_URL = "https://www.googleapis.com/oauth2/v3/certs"
  JWKS_CACHE_KEY = "google_oidc:jwks:v1"

  class << self
    # Audiences we accept: the web client id (also the `serverClientID` the
    # native SDKs request tokens for), plus the platform client ids in case a
    # native SDK issues the token for its own client.
    def client_ids
      [ ENV["GOOGLE_CLIENT_ID"], ENV["GOOGLE_IOS_CLIENT_ID"], ENV["GOOGLE_ANDROID_CLIENT_ID"] ].compact_blank
    end

    private

    # Only verified addresses may be used to match existing accounts.
    def valid_claims?(claims)
      claims["sub"].present? && claims["email"].present? &&
        ActiveModel::Type::Boolean.new.cast(claims["email_verified"]) == true
    end
  end
end
