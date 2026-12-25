require "test_helper"
require "socket"

class RemoteImageTest < ActiveSupport::TestCase
  test "never runs a command or reads a file, whatever the stored value" do
    marker = Rails.root.join("tmp", "remote_image_#{SecureRandom.hex(4)}")
    [ "|touch #{marker}", "/etc/hosts", "file:///etc/hosts", "ftp://example.com/a.jpg", "", "not a url" ].each do |value|
      assert_raises(RemoteImage::Error, value) { RemoteImage.fetch(value) }
    end
    assert_not File.exist?(marker)
  end

  test "refuses private, loopback, link-local and metadata addresses" do
    %w[
      http://127.0.0.1/a.jpg http://localhost/a.jpg http://10.0.0.5/a.jpg http://172.17.0.1/a.jpg
      http://192.168.1.1/a.jpg http://169.254.169.254/latest/meta-data/ http://[::1]/a.jpg
      http://0.0.0.0/a.jpg http://[::ffff:127.0.0.1]/a.jpg
    ].each do |url|
      error = assert_raises(RemoteImage::Error, url) { RemoteImage.fetch(url) }
      assert_match(/private address|doesn't resolve/, error.message, url)
    end
  end

  test "http_url? accepts web URLs only" do
    assert RemoteImage.http_url?("https://www.mereb.shop/cover.jpg")
    assert RemoteImage.http_url?("https://example.com/a cover with spaces.jpg")
    assert RemoteImage.http_url?("https://www.hahubooks.com/resource/img/ሰቆቃወ_ዘዬግ.jpg")
    assert_not RemoteImage.http_url?("|id")
    assert_not RemoteImage.http_url?("/rails/config/master.key")
    assert_not RemoteImage.http_url?("file:///etc/passwd")
  end

  test "returns the image, follows redirects, and refuses SVG and oversized bodies" do
    jpeg = "\xFF\xD8\xFF\xE0fake".b
    with_server(
      "/redirect" => "HTTP/1.1 302 Found\r\nLocation: /cover.jpg\r\nContent-Length: 0\r\n\r\n",
      "/cover.jpg" => "HTTP/1.1 200 OK\r\nContent-Type: image/jpeg\r\nContent-Length: #{jpeg.bytesize}\r\n\r\n#{jpeg}",
      "/evil.svg" => "HTTP/1.1 200 OK\r\nContent-Type: image/svg+xml\r\nContent-Length: 6\r\n\r\n<svg/>",
      "/huge.jpg" => "HTTP/1.1 200 OK\r\nContent-Type: image/jpeg\r\nContent-Length: #{RemoteImage::MAX_BYTES + 1}\r\n\r\n"
    ) do |base|
      # The test server is on loopback, which fetch refuses: pretend it's public.
      RemoteImage.stub(:public_address, "127.0.0.1") do
        assert_equal [ jpeg, "image/jpeg" ], RemoteImage.fetch("#{base}/redirect")
        assert_raises(RemoteImage::Error) { RemoteImage.fetch("#{base}/evil.svg") }
        assert_raises(RemoteImage::Error) { RemoteImage.fetch("#{base}/huge.jpg") }
      end
    end
  end

  test "a lasting failure is Unavailable; a passing one (5xx, rate limit) is only an Error" do
    with_server(
      "/gone.jpg" => "HTTP/1.1 404 Not Found\r\nContent-Length: 0\r\n\r\n",
      "/busy.jpg" => "HTTP/1.1 503 Service Unavailable\r\nContent-Length: 0\r\n\r\n",
      "/slow-down.jpg" => "HTTP/1.1 429 Too Many Requests\r\nContent-Length: 0\r\n\r\n",
      "/page.html" => "HTTP/1.1 200 OK\r\nContent-Type: text/html\r\nContent-Length: 2\r\n\r\nhi"
    ) do |base|
      RemoteImage.stub(:public_address, "127.0.0.1") do
        assert_raises(RemoteImage::Unavailable) { RemoteImage.fetch("#{base}/gone.jpg") }
        assert_raises(RemoteImage::Unavailable) { RemoteImage.fetch("#{base}/page.html") }
        %w[/busy.jpg /slow-down.jpg].each do |path|
          error = assert_raises(RemoteImage::Error) { RemoteImage.fetch("#{base}#{path}") }
          assert_not_kind_of RemoteImage::Unavailable, error, path
        end
      end
    end
    assert_raises(RemoteImage::Unavailable) { RemoteImage.fetch("|id") }
  end

  private

  def with_server(routes)
    server = TCPServer.new("127.0.0.1", 0)
    thread = Thread.new do
      loop do
        client = server.accept
        path = client.gets.to_s.split[1]
        while (line = client.gets) && line != "\r\n"; end
        client.write(routes.fetch(path, "HTTP/1.1 404 Not Found\r\nContent-Length: 0\r\n\r\n"))
        client.close
      end
    rescue IOError
    end
    yield "http://litloop-test.example:#{server.addr[1]}"
  ensure
    server&.close
    thread&.kill
  end
end
