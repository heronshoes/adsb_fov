# frozen_string_literal: true

require "date"
require "fileutils"
require "json"
require "time"
require "zlib"

module AdsbFov
  # The traces near an observer, kept in a file a day (of UTC), from the
  # daily archive of adsb.lol.
  #
  #   store = AdsbFov::TrackStore.new(observer:)
  #   store.fetch(Date.new(2026, 12, 4)) # 3.4 GB pass by, for some minutes
  #   store.tracks(from..to)             # => [Track, ...]
  #
  # Nothing is downloaded but by #fetch. The files have the points as
  # published (under the ODbL), so that they can be read anew by later
  # versions.
  class TrackStore
    # A day of the range has not been fetched.
    class Missing < Error; end

    # More traces than these that cannot be read mean another format.
    BAD_AT_MOST = 0.01
    # The fixes this long before and after the range are given too [s].
    MARGIN = 2 * Track::MAX_GAP

    attr_reader :region, :dir

    # dir :: $XDG_CACHE_HOME/adsb_fov or ~/.cache/adsb_fov if nil
    def initialize(observer:, radius_km: 150, dir: nil, archive: Sources::Archive.new)
      @region = Region.new(observer, radius_km:)
      @dir = dir || File.join(ENV.fetch("XDG_CACHE_HOME") { File.expand_path("~/.cache") }, "adsb_fov")
      @archive = archive
    end

    def path(date) = File.join(dir, "archive", region.name, "#{date.iso8601}.jsonl.gz")
    def fetched?(date) = File.exist?(path(date))

    # Downloads the day unless it is here. Returns the path of its file.
    # Yields the number of the traces read so far, every 1000.
    def fetch(date, &)
      path = path(date)
      return path if fetched?(date)

      release = @archive.release(date)
      FileUtils.mkdir_p(File.dirname(path))
      partial = "#{path}.#{Process.pid}.partial"
      write(partial, date, release, &)
      File.rename(partial, path)
      path
    ensure
      FileUtils.rm_f(partial) if partial
    end

    # The Tracks with fixes within +range+ (of Times), with the altitudes
    # corrected by all those of the days.
    def tracks(range)
      from = range.begin.to_f - MARGIN
      to = range.end.to_f + MARGIN
      days = read(days_of(range))
      correction = AltitudeCorrection.new(days)
      days.filter_map do |track|
        kept = correction.apply(track).slice(from, to)
        kept unless kept.empty?
      end
    end

    # The days of UTC that +range+ touches.
    def days_of(range) = (range.begin.getutc.to_date..range.end.getutc.to_date).to_a

    private

    def write(path, date, release)
      counts = { read: 0, kept: 0, bad: 0 }
      Zlib::GzipWriter.open(path) do |file|
        file.puts(JSON.generate(header(date, release)))
        @archive.each_trace(date, release:) do |json|
          keep(json, file, counts)
          yield counts[:read] if block_given? && (counts[:read] % 1000).zero?
        end
      end
      check(release, counts)
    end

    def header(date, release)
      { format: "adsb_fov-traces", version: 1, date: date.iso8601, region: region.name, source: release.name,
        license: "Contains information from adsb.lol, made available under the ODbL 1.0 " \
                 "(https://opendatacommons.org/licenses/odbl/1-0/)" }
    end

    def keep(json, file, counts)
      counts[:read] += 1
      return unless region.maybe_in?(json)

      clipped = region.clip(JSON.parse(json)) or return
      Readsb.trace(clipped) # so that the file can be read
      file.puts(JSON.generate(clipped))
      counts[:kept] += 1
    rescue JSON::ParserError, KeyError, TypeError, NoMethodError, ArgumentError, Readsb::FormatError
      counts[:bad] += 1
    end

    def check(release, counts)
      return if counts[:read].positive? && counts[:bad] <= counts[:read] * BAD_AT_MOST

      raise Error, "the traces of #{release.name} cannot be read (#{counts[:bad]} of #{counts[:read]} bad)"
    end

    # The Tracks of +dates+, those of one aircraft joined.
    def read(dates)
      missing = dates.reject { |date| fetched?(date) }
      raise Missing, "not fetched: #{missing.join(", ")} (TrackStore#fetch)" unless missing.empty?

      dates.flat_map { |date| read_day(date) }.group_by { |track| track.aircraft.hex }.values.map { |same| join(same) }
    end

    def join(tracks)
      tracks.one? ? tracks.first : Track.new(aircraft: tracks.last.aircraft, fixes: tracks.flat_map(&:fixes))
    end

    def read_day(date)
      Zlib::GzipReader.open(path(date)) { |file| file.each_line.drop(1).map { |line| Readsb.trace(line) } }
    end
  end
end
