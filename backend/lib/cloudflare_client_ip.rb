require "ipaddr"

# Behind Cloudflare and Coolify's proxy, Rails sees a Cloudflare edge address
# as the client: the proxy replaces X-Forwarded-For with the address that
# connected to it. Everyone behind one Cloudflare data centre would then share
# one per-IP rate limit (sign in, password reset, ...). Cloudflare sends the
# visitor's address in CF-Connecting-IP, so use that, but only when the
# request really came from Cloudflare: anyone connecting directly could send
# the header too.
#
# Behind cloudflared (a tunnel), the visitor's address already arrives in
# X-Forwarded-For, so remote_ip isn't a Cloudflare address and nothing changes.
#
# Ranges from https://www.cloudflare.com/ips (checked 2026-12-25).
class CloudflareClientIp
  RANGES = %w[
    173.245.48.0/20 103.21.244.0/22 103.22.200.0/22 103.31.4.0/22 141.101.64.0/18
    108.162.192.0/18 190.93.240.0/20 188.114.96.0/20 197.234.240.0/22 198.41.128.0/17
    162.158.0.0/15 104.16.0.0/13 104.24.0.0/14 172.64.0.0/13 131.0.72.0/22
    2400:cb00::/32 2606:4700::/32 2803:f800::/32 2405:b500::/32 2405:8100::/32
    2a06:98c0::/29 2c0f:f248::/32
  ].map { |range| IPAddr.new(range) }.freeze

  def self.cloudflare?(address)
    ip = IPAddr.new(address.to_s)
    RANGES.any? { |range| range.family == ip.family && range.include?(ip) }
  rescue IPAddr::Error
    false
  end

  def self.valid_ip?(address)
    IPAddr.new(address.to_s)
    true
  rescue IPAddr::Error
    false
  end

  def initialize(app)
    @app = app
  end

  # Runs after ActionDispatch::RemoteIp, which leaves its answer in the env.
  def call(env)
    visitor = env["HTTP_CF_CONNECTING_IP"].to_s.strip
    if visitor.present? && self.class.valid_ip?(visitor)
      peer = (env["action_dispatch.remote_ip"] || env["REMOTE_ADDR"]).to_s
      env["action_dispatch.remote_ip"] = visitor if self.class.cloudflare?(peer)
    end
    @app.call(env)
  end
end
