# frozen_string_literal: true

require "json"
require "rubygems/package"
require "zlib"

module AdsbFov
  module Sources
    # The daily archive of adsb.lol on GitHub: the traces of all the aircraft
    # of the world over a day of UTC, 3.4 GB, out about 03:30 UTC the day
    # after. It is read as it comes and not kept.
    #
    #   AdsbFov::Sources::Archive.new.each_trace(Date.new(2026, 12, 4)) { |json| ... }
    #
    # The archive is one tar in parts, whose members come in no fixed order.
    # An interrupted download goes on from where it was, and each part is
    # checked by its size and its digest. The last traces are given before the
    # check of the last part: what is made of them counts only when
    # #each_trace returns.
    class Archive
      # There is no archive of the day (yet).
      class NotFound < Error; end

      # A day as published: its name and its parts (Downloads) in order.
      Release = Data.define(:name, :parts) do
        def size = parts.sum(&:size)
      end

      API = "https://api.github.com/repos/adsblol/globe_history_%<year>d/releases/tags/" \
            "v%<day>s-planes-readsb-%<server>s-0"
      # Either may be missing a day or have lost a part of it.
      SERVERS = %w[prod staging].freeze
      # The first server is taken unless the other has this many times as much.
      MUCH_MORE = 1.5
      GZIP = "\x1F\x8B".b.freeze

      # wait :: seconds before a download is tried again (Download)
      def initialize(http: HTTP.new, wait: 5)
        @http = http
        @wait = wait
      end

      # The Release of +date+ to be read.
      def release(date)
        found = SERVERS.filter_map { |server| release_of(date, server) }
        raise NotFound, "no archive of #{date} (they are out about 03:30 UTC the day after)" if found.empty?

        found.drop(1).reduce(found.first) { |best, other| other.size > best.size * MUCH_MORE ? other : best }
      end

      # Yields the JSON of each trace of +date+ (or of its +release+).
      def each_trace(date, release: release(date))
        io = ChunkIO.new(chunks(release))
        Gem::Package::TarReader.new(io).each do |entry|
          yield text_of(entry) if entry.file? && File.basename(entry.full_name).start_with?("trace_full_")
        end
        nil while io.read(1 << 20) # to the end, where the last part is checked
      rescue Gem::Package::Error, Zlib::Error => e
        raise Download::Corrupt, "#{release.name}: #{e.message}"
      end

      private

      def release_of(date, server)
        url = format(API, year: date.year, day: date.strftime("%Y.%m.%d"), server:)
        body = +""
        @http.get(url) { |chunk| body << chunk }
        document = JSON.parse(body)
        parts = parts_of(document.fetch("assets"))
        Release.new(name: document.fetch("tag_name"), parts:) unless parts.empty?
      rescue HTTP::StatusError => e
        raise unless e.status == 404
      end

      def parts_of(assets)
        tars = assets.select { |asset| asset["name"].match?(/\.tar(\.[a-z]{2})?\z/) }
        tars.sort_by { |asset| asset["name"] }.map do |asset|
          Download.new(url: asset.fetch("browser_download_url"), size: asset.fetch("size"),
                       sha256: asset["digest"]&.delete_prefix("sha256:"))
        end
      end

      def chunks(release)
        Enumerator.new do |out|
          release.parts.each { |part| part.each_chunk(@http, wait: @wait) { |chunk| out << chunk } }
        end
      end

      def text_of(entry)
        bytes = entry.read || "".b
        bytes = Zlib.gunzip(bytes) if bytes.start_with?(GZIP)
        bytes.force_encoding(Encoding::UTF_8)
      end
    end
  end
end
