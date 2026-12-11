# One-way digests of secrets handed to devices (API tokens, pairing device
# codes). Only the digest is stored, so a database leak reveals no usable
# secret. Keyed with secret_key_base: digests can't be precomputed elsewhere.
module SecretDigest
  def self.digest(raw)
    OpenSSL::HMAC.hexdigest("SHA256", Rails.application.secret_key_base, raw.to_s)
  end
end
