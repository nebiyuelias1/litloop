# frozen_string_literal: true

require "net/http"
require "json"

# Validates OpenID Connect id_tokens (RS256, signature checked against the
# provider's JWKS). Subclasses define ISSUER, JWKS_URL and JWKS_CACHE_KEY, and
# may override +valid_claims?+ for provider-specific checks.
class OidcValidator
  class << self
    # Returns the validated claims hash, or nil when the token is not a valid,
    # current id_token for this client.
    # `client_id` may be a single audience or an array of accepted audiences.
    # `jwks_loader` may be a JWKS hash, or a callable that receives the JWT
    # loader options (used by tests to simulate key rotation).
    def validate(id_token:, client_id:, nonce: nil, jwks_loader: nil)
      return nil if id_token.blank? || Array(client_id).compact_blank.empty?

      claims, = JWT.decode(
        id_token,
        nil,
        true,
        algorithms: [ "RS256" ],
        iss: self::ISSUER,
        verify_iss: true,
        aud: client_id,
        verify_aud: true,
        verify_expiration: true,
        jwks: jwks_loader_for(jwks_loader)
      )

      return nil if nonce.present? && claims["nonce"].to_s != nonce
      return nil unless valid_claims?(claims)

      claims
    rescue StandardError => e
      Rails.logger.warn("#{name} validation failed: #{e.class}: #{e.message}")
      nil
    end

    private

    def valid_claims?(_claims)
      true
    end

    def jwks_loader_for(jwks_loader)
      if jwks_loader.respond_to?(:call)
        jwks_loader
      elsif jwks_loader
        ->(_options) { jwks_loader }
      else
        ->(options) {
          # ruby-jwt calls the loader with invalidate: true when the token's kid
          # is missing from the cached keys (signing key rotation). Refetch at
          # most once a minute, so tokens with made-up kids can't make every
          # request block on a fetch from the provider.
          if options && (options[:invalidate] || options[:invalidated]) &&
              Rails.cache.write("#{self::JWKS_CACHE_KEY}:refetched", true, unless_exist: true, expires_in: 1.minute)
            Rails.cache.delete(self::JWKS_CACHE_KEY)
          end
          cached_jwks
        }
      end
    end

    def cached_jwks
      Rails.cache.fetch(self::JWKS_CACHE_KEY, expires_in: 1.hour) do
        jwks = JSON.parse(Net::HTTP.get(URI(self::JWKS_URL)))
        # We verify RS256 tokens only, and ruby-jwt cannot import every key
        # type providers publish (Telegram also lists EC and OKP keys).
        jwks["keys"] = jwks["keys"].select { |key| key["kty"] == "RSA" }
        jwks
      end
    end
  end
end
