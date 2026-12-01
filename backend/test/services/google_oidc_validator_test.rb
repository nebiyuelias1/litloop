require "test_helper"

class GoogleOidcValidatorTest < ActiveSupport::TestCase
  WEB_CLIENT_ID = "web-client.apps.googleusercontent.com"
  IOS_CLIENT_ID = "ios-client.apps.googleusercontent.com"
  NONCE = "googlenonce123"

  setup do
    @key = OpenSSL::PKey::RSA.generate(2048)
    @loader = ->(_options) { { keys: [ jwk(@key) ] } }
  end

  test "validates a token for an accepted audience" do
    result = validate(mint(claims))

    assert_equal "1234567890", result["sub"]
    assert_equal "reader@example.com", result["email"]
  end

  test "accepts the short issuer form" do
    assert validate(mint(claims.merge(iss: "accounts.google.com")))
  end

  test "accepts any of several client ids" do
    assert validate(mint(claims.merge(aud: IOS_CLIENT_ID)), client_id: [ WEB_CLIENT_ID, IOS_CLIENT_ID ])
  end

  test "rejects a wrong audience" do
    assert_nil validate(mint(claims.merge(aud: "someone-else.apps.googleusercontent.com")))
  end

  test "rejects a wrong issuer" do
    assert_nil validate(mint(claims.merge(iss: "https://oauth.telegram.org")))
  end

  test "rejects an expired token" do
    assert_nil validate(mint(claims.merge(exp: 1.hour.ago.to_i)))
  end

  test "rejects a token signed by an unknown key" do
    rogue = OpenSSL::PKey::RSA.generate(2048)
    assert_nil validate(JWT.encode(claims, rogue, "RS256", { kid: jwk(rogue)[:kid] }))
  end

  test "rejects a nonce mismatch" do
    assert_nil validate(mint(claims), nonce: "other")
  end

  test "rejects an unverified email" do
    assert_nil validate(mint(claims.merge(email_verified: false)))
  end

  test "rejects a token without an email" do
    assert_nil validate(mint(claims.except(:email)))
  end

  test "rejects when no client id is configured" do
    assert_nil validate(mint(claims), client_id: [])
  end

  test "client_ids lists the configured ids" do
    with_env("GOOGLE_CLIENT_ID" => WEB_CLIENT_ID, "GOOGLE_IOS_CLIENT_ID" => IOS_CLIENT_ID, "GOOGLE_ANDROID_CLIENT_ID" => "") do
      assert_equal [ WEB_CLIENT_ID, IOS_CLIENT_ID ], GoogleOidcValidator.client_ids
    end
  end

  private

  def validate(token, client_id: WEB_CLIENT_ID, nonce: NONCE)
    GoogleOidcValidator.validate(id_token: token, client_id: client_id, nonce: nonce, jwks_loader: @loader)
  end

  def claims
    now = Time.now.to_i
    {
      iss: "https://accounts.google.com",
      aud: WEB_CLIENT_ID,
      sub: "1234567890",
      email: "reader@example.com",
      email_verified: true,
      name: "Test Reader",
      iat: now,
      exp: now + 1.hour,
      nonce: NONCE
    }
  end

  def mint(claims_hash)
    JWT.encode(claims_hash, @key, "RS256", { kid: jwk(@key)[:kid] })
  end

  def jwk(key)
    JWT::JWK.new(key).export
  end

  def with_env(vars)
    old = vars.keys.to_h { |k| [ k, ENV[k] ] }
    vars.each { |k, v| ENV[k] = v }
    yield
  ensure
    old.each { |k, v| ENV[k] = v }
  end
end
