require "ipaddr"
require "net/http"
require "resolv"

# Downloads an image from a public http(s) URL, for the book cover proxy.
#
# Book covers are URLs anyone can save, so this must never be URI.open: on
# Ruby 3.x a value like "|cmd" runs a shell command and "/path" reads a local
# file. It only speaks http(s), only connects to public addresses (checked on
# every redirect, and the connection goes to the address that was checked, so
# DNS can't swap in another), only returns raster images (an SVG served from
# our origin could run script), and caps the size.
class RemoteImage
  class Error < StandardError; end
  # The image isn't there and won't be on a retry (gone, not an image, not a
  # usable URL). Other errors (5xx, rate limits, timeouts, DNS) may pass.
  class Unavailable < Error; end

  MAX_BYTES = 5.megabytes
  MAX_REDIRECTS = 3
  TIMEOUT = 5
  CONTENT_TYPES = %w[image/jpeg image/png image/gif image/webp image/avif].freeze

  BLOCKED_RANGES = %w[
    0.0.0.0/8 10.0.0.0/8 100.64.0.0/10 127.0.0.0/8 169.254.0.0/16 172.16.0.0/12
    192.0.0.0/24 192.168.0.0/16 198.18.0.0/15 224.0.0.0/3
    ::/128 ::1/128 ::ffff:0:0/96 64:ff9b::/96 fc00::/7 fe80::/10 ff00::/8
  ].map { |range| IPAddr.new(range) }.freeze

  # Whether a stored cover can be fetched at all: an absolute http(s) URL.
  def self.http_url?(url)
    uri = parse(url)
    uri.is_a?(URI::HTTP) && uri.hostname.present?
  rescue Error
    false
  end

  # Returns [body, content_type], or raises RemoteImage::Error.
  def self.fetch(url)
    uri = parse(url)

    (MAX_REDIRECTS + 1).times do
      raise Unavailable, "not an http(s) URL" unless uri.is_a?(URI::HTTP) && uri.hostname.present?

      response, body = get(uri, public_address(uri.hostname))
      case response
      when Net::HTTPRedirection
        location = response["location"].presence or raise Unavailable, "redirect without a location"
        uri = parse(URI.join(uri.to_s, escape(location)).to_s)
      when Net::HTTPSuccess
        return [ body, response.content_type ]
      else
        raise (lasting_status?(response.code) ? Unavailable : Error), "HTTP #{response.code}"
      end
    end
    raise Unavailable, "too many redirects"
  end

  def self.parse(url)
    URI.parse(escape(url.to_s.strip))
  rescue URI::InvalidURIError => e
    raise Unavailable, e.message
  end

  # Stored covers can contain spaces and non-ASCII (e.g. Amharic file names),
  # which URI.parse rejects: percent-encode them as a browser would.
  def self.escape(url) = url.gsub(/[^\x21-\x7E]/) { |char| char.bytes.map { |byte| format("%%%02X", byte) }.join }

  def self.public_address(host)
    addresses = Resolv.getaddresses(host)
    raise Error, "#{host} doesn't resolve" if addresses.empty?

    ips = addresses.map { |address| IPAddr.new(address) }
    raise Unavailable, "#{host} resolves to a private address" if ips.any? { |ip| blocked?(ip) }

    # IPv4 first: containers often have no IPv6 route.
    (ips.find(&:ipv4?) || ips.first).to_s
  end

  # 4xx means this URL is wrong for good, except "slow down" and "try again".
  def self.lasting_status?(code) = code.to_i.between?(400, 499) && ![ 408, 425, 429 ].include?(code.to_i)

  def self.blocked?(ip) = BLOCKED_RANGES.any? { |range| range.family == ip.family && range.include?(ip) }

  def self.get(uri, address)
    http = Net::HTTP.new(uri.hostname, uri.port)
    http.ipaddr = address
    http.use_ssl = uri.scheme == "https"
    http.open_timeout = http.read_timeout = http.write_timeout = TIMEOUT

    body = nil
    http.start do
      response = http.request_get(uri.request_uri, "Accept" => CONTENT_TYPES.join(", ")) do |res|
        next unless res.is_a?(Net::HTTPSuccess)

        raise Unavailable, "not an image (#{res.content_type})" unless CONTENT_TYPES.include?(res.content_type)
        raise Unavailable, "too large" if res.content_length.to_i > MAX_BYTES

        body = +""
        res.read_body do |chunk|
          body << chunk
          raise Unavailable, "too large" if body.bytesize > MAX_BYTES
        end
      end
      [ response, body ]
    end
  rescue Error
    raise
  rescue StandardError => e
    raise Error, "#{e.class}: #{e.message}"
  end

  private_class_method :parse, :escape, :public_address, :lasting_status?, :blocked?, :get
end
