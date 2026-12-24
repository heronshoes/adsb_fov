# frozen_string_literal: true

require "fileutils"
require "json"
require "net/http"
require "time"
require "uri"
require "zlib"

module AdsbFov
  module Sources
    # The live API of adsb.lol (https://api.adsb.lol), by the number of its
    # requests: 500 a day and 10 a minute without a key. With one the server
    # does not tell how many are left, so they are counted here (DayCount).
    #
    #   api = AdsbFov::Sources::Api.new   # the key of ENV["ADSB_LOL_API_KEY"], if any
    #   api.point(35.7, 139.8, 60)        # => JSON text of the aircraft there now
    #   api.recent("850e36")              # => JSON text of the last 92 points, or nil
    #   api.remaining                     # => 498, requests left today
    #
    # A request without an answer is made again to the other servers (Servers).
    # Without one from TRIES of them, and after any answer but 200 (and
    # 404 for #recent), no request is made for some time: as told by the server when there were too many, until
    # #resume! when refused (a key lasts 30 days), else for PAUSE. So it is
    # too once not more than +reserve+ are left of the day. The halt is in a
    # file, to hold for the other processes too, and raises Halted.
    #
    # Neither the key nor the place asked for is in the errors and the file.
    class Api
      URL = "https://api.adsb.lol"
      KEY = "ADSB_LOL_API_KEY"
      PAUSE = 60 # s
      TRIES = 3
      PER_DAY = 500 # without a key, and with an anonymous one
      ADDRESS = /\A\h{6}\z/ # of ICAO
      REFUSED = [401, 403].freeze
      OPTIONS = { open_timeout: 4, read_timeout: 15, ignore_eof: false }.freeze
      GZIP = "\x1F\x8B".b.freeze

      # Raised while no requests are made.
      class Halted < Error
        # The Time after which to ask again, nil if not before #resume!.
        attr_reader :until

        def initialize(reason, resume_at)
          @until = resume_at
          super("no requests to adsb.lol #{resume_at ? "until #{resume_at.iso8601}" : "until Api#resume!"}: #{reason}")
        end
      end

      # Requests made by this object.
      attr_reader :requests

      # dir       :: for the file of the halt; $XDG_CACHE_HOME/adsb_fov or
      #              ~/.cache/adsb_fov if nil
      # per_day   :: requests a day the key is good for; not used without a key
      # reserve   :: requests of the day not to use
      # transport :: called with the URI and the headers, gives the status, the
      #              headers (a Hash, small letters) and the body (for tests)
      def initialize(key: ENV.fetch(KEY, nil), dir: nil, per_day: PER_DAY, reserve: 10,
                     transport: method(:http_get), clock: -> { Time.now })
        @key = key unless key.to_s.empty?
        @dir = dir || File.join(ENV.fetch("XDG_CACHE_HOME") { File.expand_path("~/.cache") }, "adsb_fov")
        @reserve = reserve
        @transport = transport
        @clock = clock
        @servers = Servers.new
        @day_count = DayCount.new(File.join(@dir, "api", "COUNT"), per_day:, clock:) if @key
        @requests = 0
      end

      # Requests left of the day: by the last answer that told it (nil before),
      # or with a key by the count of those made with one from this +dir+.
      def remaining = @told || @day_count&.left

      # The aircraft within +radius+ nautical miles (250 at most) of a place.
      def point(lat, lon, radius) = get("/v2/point/#{lat}/#{lon}/#{radius}", "point")

      # The trace of an aircraft until some 3 to 15 s ago; nil if there is none.
      def recent(hex)
        raise ArgumentError, "not an ICAO address: #{hex.inspect}" unless hex.match?(ADDRESS)

        get("/1/trace/recent/#{hex}", "trace", none: 404)
      end

      # Ends the halt.
      def resume! = FileUtils.rm_f(halt_path)

      def inspect = "#<#{self.class} #{@key ? "with" : "without"} a key, #{requests} requests>"

      private

      def get(path, name, none: nil)
        check_halt
        status, headers, body = request(URI("#{URL}#{path}"), name)
        halt(*pause(status, headers, name)) unless [200, none].include?(status)
        count(headers)
        text(body) if status == 200
      rescue Zlib::Error => e
        halt("#{name}: #{e.class}", PAUSE)
      end

      def request(uri, name)
        headers = { "User-Agent" => "adsb_fov/#{VERSION}", "Accept-Encoding" => "gzip" }
        headers["x-api-key"] = @key if @key
        tries = 0
        begin
          @requests += 1
          @day_count&.add
          @transport.call(uri, headers)
        rescue *HTTP::NETWORK_ERRORS => e
          retry if (tries += 1) < TRIES
          halt("#{name}: no answer (#{e.class})", PAUSE)
        end
      end

      # Redirects are not followed, so that the key goes nowhere else.
      def http_get(uri, headers)
        @servers.with(uri.host) do |ipaddr|
          Net::HTTP.start(uri.host, uri.port, use_ssl: true, ipaddr:, **OPTIONS) do |http|
            response = http.request(Net::HTTP::Get.new(uri, headers))
            [response.code.to_i, response.each_header.to_h, response.body.to_s]
          end
        end
      end

      # The traces come in gzip whatever is asked for.
      def text(body)
        body = Zlib.gunzip(body) if body.b.start_with?(GZIP)
        body.dup.force_encoding(Encoding::UTF_8)
      end

      # Not all answers tell how many are left; those to a key do not.
      def count(headers)
        told = headers["x-ratelimit-remaining"]
        seconds = told ? headers["x-ratelimit-reset"].to_i.nonzero? || 3600 : @day_count&.seconds_left
        return unless seconds

        @told = told&.to_i
        write_halt("#{remaining} requests left of the day", seconds) if remaining <= @reserve
      end

      # The reason and the seconds of the halt after a status, nil for until #resume!.
      def pause(status, headers, name)
        reason = "#{name}: HTTP #{status}"
        case status
        when 429 then [reason, [headers["retry-after"].to_i, 0].max.then { |s| s.zero? ? PAUSE : s }]
        when *REFUSED then ["#{reason}, refused#{" (has the key expired?)" if @key}", nil]
        else [reason, PAUSE]
        end
      end

      def halt(reason, seconds) = raise(Halted.new(reason, write_halt(reason, seconds)))

      # Returns the Time of its end.
      def write_halt(reason, seconds)
        resume_at = (@clock.call + seconds).utc.round if seconds
        FileUtils.mkdir_p(File.dirname(halt_path))
        partial = "#{halt_path}.#{Process.pid}.partial"
        File.write(partial, JSON.generate(reason:, until: resume_at&.iso8601))
        File.rename(partial, halt_path)
        resume_at
      end

      def check_halt
        halted = JSON.parse(File.read(halt_path))
        resume_at = halted["until"] && Time.iso8601(halted["until"])
        raise Halted.new(halted["reason"], resume_at) if resume_at.nil? || @clock.call < resume_at
      rescue Errno::ENOENT
        nil
      end

      def halt_path = File.join(@dir, "api", "HALT.json")
    end
  end
end
