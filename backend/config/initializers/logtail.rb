# Logtail's Rack integration logs every request's headers and query string.
# Keep credentials out of those logs (and out of Logtail):
if defined?(Logtail::Integrations::Rack::HTTPEvents)
  # Session/remember-me cookies, CSRF tokens, and Referer URLs that can carry
  # one-time sign-in tokens (e.g. /google_login/oidc?id_token=…).
  Logtail::Integrations::Rack::HTTPEvents.http_header_filters = %w[
    Authorization Proxy-Authorization Cookie Set-Cookie Referer X-CSRF-Token
  ]

  # Native sign-in callbacks carry the provider token in the query string,
  # which Logtail logs verbatim. Rails' own log line for these requests still
  # appears, with the token filtered (filter_parameter_logging.rb).
  TOKEN_IN_QUERY_PATHS = %w[
    /google_login/oidc /telegram_login/oidc /line_login/native /line_login/callback
    /telegram_mini_app/login
  ].freeze
  Logtail::Integrations::Rack::HTTPEvents.silence_request = lambda do |_env, request|
    TOKEN_IN_QUERY_PATHS.include?(request.path)
  end
end
