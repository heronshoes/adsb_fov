# frozen_string_literal: true

require "net/http"
require "openssl"
require "uri"

module AdsbFov
  module Sources
    # GET requests whose body is given in pieces, following the redirects.
    class HTTP
      # A response other than that asked for.
      class StatusError < Error
        attr_reader :status

        def initialize(status, host)
          @status = status
          super("HTTP #{status} from #{host}")
        end

        def temporary? = status >= 500
      end

      # What is raised without a valid response.
      NETWORK_ERRORS = [SocketError, SystemCallError, IOError, Timeout::Error, OpenSSL::SSL::SSLError,
                        Net::ProtocolError, Net::HTTPBadResponse].freeze
      REDIRECTS = 5
      HEADERS = { "User-Agent" => "adsb_fov/#{VERSION}", "Accept-Encoding" => "identity" }.freeze
      # Net::HTTP takes a body cut short for a whole one unless told not to.
      OPTIONS = { open_timeout: 30, read_timeout: 60, ignore_eof: false }.freeze

      # Yields the pieces of the body at +url+, from the byte +from+ on.
      def get(url, from: 0, &)
        uri = URI(url)
        REDIRECTS.times { uri = request(uri, from, &) or return }
        raise Error, "too many redirects from #{URI(url).host}"
      end

      private

      # The URI to go on to, or nil when the body has been given.
      def request(uri, from, &)
        headers = from.zero? ? HEADERS : HEADERS.merge("Range" => "bytes=#{from}-")
        Net::HTTP.start(uri.host, uri.port, use_ssl: uri.scheme == "https", **OPTIONS) do |http|
          http.request(Net::HTTP::Get.new(uri, headers)) do |response|
            return uri + response["location"] if response.is_a?(Net::HTTPRedirection) && response["location"]
            raise StatusError.new(response.code.to_i, uri.host) unless response.code == (from.zero? ? "200" : "206")

            response.read_body(&)
          end
        end
        nil
      end
    end
  end
end
