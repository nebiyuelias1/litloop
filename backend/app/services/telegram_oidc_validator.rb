# frozen_string_literal: true

# Validates id_tokens from Telegram Login (OpenID Connect).
# See https://core.telegram.org/bots/telegram-login
class TelegramOidcValidator < OidcValidator
  ISSUER = "https://oauth.telegram.org"
  JWKS_URL = ENV.fetch("TELEGRAM_OIDC_JWKS_URL", "https://oauth.telegram.org/.well-known/jwks.json")
  JWKS_CACHE_KEY = "telegram_oidc:jwks:v2"
end
