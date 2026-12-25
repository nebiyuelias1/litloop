require "test_helper"

class CloudflareClientIpTest < ActiveSupport::TestCase
  test "uses CF-Connecting-IP when Cloudflare connected (through a private proxy)" do
    assert_equal "198.51.100.7", remote_ip_for("172.18.0.2", "HTTP_X_FORWARDED_FOR" => "162.158.1.1", "HTTP_CF_CONNECTING_IP" => "198.51.100.7")
    assert_equal "2001:db8::7", remote_ip_for("2606:4700::1", "HTTP_CF_CONNECTING_IP" => "2001:db8::7")
  end

  test "ignores CF-Connecting-IP from anyone but Cloudflare" do
    assert_equal "203.0.113.9", remote_ip_for("203.0.113.9", "HTTP_CF_CONNECTING_IP" => "198.51.100.7")
    assert_equal "203.0.113.9", remote_ip_for("172.18.0.2", "HTTP_X_FORWARDED_FOR" => "203.0.113.9", "HTTP_CF_CONNECTING_IP" => "198.51.100.7")
  end

  test "ignores a CF-Connecting-IP that isn't an address" do
    assert_equal "162.158.1.1", remote_ip_for("162.158.1.1", "HTTP_CF_CONNECTING_IP" => "not-an-ip")
  end

  test "is in the middleware stack after RemoteIp" do
    middlewares = Rails.application.middleware.map(&:klass)
    assert_operator middlewares.index(CloudflareClientIp), :>, middlewares.index(ActionDispatch::RemoteIp)
  end

  private

  def remote_ip_for(remote_addr, headers = {})
    seen = nil
    app = ->(env) { seen = ActionDispatch::Request.new(env).remote_ip; [ 200, {}, [] ] }
    stack = ActionDispatch::RemoteIp.new(CloudflareClientIp.new(app))
    stack.call(Rack::MockRequest.env_for("/", { "REMOTE_ADDR" => remote_addr }.merge(headers)))
    seen
  end
end
