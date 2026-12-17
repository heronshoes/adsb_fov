# frozen_string_literal: true

module AdsbFov
  # The aircraft in the field of view of a camera now, or some minutes ago,
  # from the live API of adsb.lol.
  #
  #   live = AdsbFov::Live.new(observer:, camera:)
  #   live.passes((now - 30)..now)  # => [Pass, ...]
  #
  # Its requests are few a day (Sources::Api), so ask when there is something
  # to tell, not all the time. One is for the aircraft around (the place
  # rounded to 0.1 deg), and one for each that may have been on the image in
  # the range. What was got is used again: asking for the same range costs
  # nothing more, and for one that goes on not more often than +interval+.
  #
  # Sources::Api::Halted is raised when no more requests can be made for now.
  # What was got until then is kept: asking again after its #until, within
  # CARRY_ON, goes on from there.
  #
  # After the last position, 3 to 15 s ago, an aircraft goes straight on for
  # REACH at most, and less where the error gets more than max_error_deg
  # (Position#extrapolated?). Not for use by some threads at the same time.
  class Live
    # A range may begin so long ago [s]. The traces have 92 points, which are
    # 2 minutes of an aircraft that turns, and 5 to 20 of the others.
    OLDEST = 300.0
    REACH = 15.0 # s
    # The requests of a question halted are not made again for so long [s]; a
    # halt after too many is until the next minute.
    CARRY_ON = 90.0
    # A trace has what was received so long before it was asked for [s].
    LATE = 20.0
    HIGHEST_KM = 13.5 # of the airliners
    KM_PER_NMI = 1.852
    FARTHEST_NMI = 250

    # tracks :: of the aircraft around, with one Fix each
    # at     :: when it was asked for [Unix time]
    Snapshot = Data.define(:tracks, :at)
    # track :: nil if there is none
    Trace = Data.define(:track, :at)
    private_constant :Snapshot, :Trace

    # Seconds between two requests for the same.
    attr_reader :interval

    # The limits are those of Finder.
    def initialize(observer:, camera:, api: Sources::Api.new, interval: 10.0, min_elevation_deg: 5.0,
                   max_range_km: nil, max_error_deg: 0.5, clock: -> { Time.now })
      @observer = observer
      @api = api
      @interval = interval
      @limits = { min_elevation_deg:, max_range_km:, max_error_deg: }
      @clock = clock
      @traces = {}
      self.camera = camera
    end

    # Takes another camera, e.g. once it has turned. What was got is kept.
    def camera=(camera)
      @view = View.new(observer: @observer, camera:)
      @candidates = Candidates.new(@view, **@limits.slice(:min_elevation_deg, :max_range_km))
      radius_km = radius_km()
      @snapshot = nil if @region && radius_km > @region.radius_km
      @region = Region.new(@observer, radius_km:)
    end

    # As of Finder, within +range+ (of Times).
    def passes(range) = finder(range).passes(range)
    def unlocated(range) = finder(range).unlocated(range)
    def at(time) = finder(time..time).at(time)

    # The Finder of the aircraft that may be on the image within +range+.
    def finder(range)
      now = @clock.call.to_f
      raise ArgumentError, "the range begins more than #{OLDEST.to_i} s ago" if range.begin.to_f < now - OLDEST

      @traces.delete_if { |_, trace| trace.at < now - OLDEST }
      @begun = now unless @begun && now - @begun < CARRY_ON
      around = around(range, now)
      tracks = @candidates.of(around, range).filter_map { |track| follow(track, range, now) }
      @begun = nil
      correction = correction(around, tracks)
      Finder.new(observer: @observer, camera: @view.camera, tracks: tracks.map { |track| correction.apply(track) },
                 **@limits)
    end

    def inspect = "#<#{self.class}>"

    private

    # As far as an aircraft on the image may be, and may have flown since.
    def radius_km
      lowest = [@view.lowest_deg, @limits[:min_elevation_deg], 1.0].max
      far = [HIGHEST_KM / Math.tan(lowest * DEG2RAD), @limits[:max_range_km] || Float::INFINITY].min
      [far + Candidates::FASTEST_KM_S * OLDEST, FARTHEST_NMI * KM_PER_NMI - Region::ROUNDING_KM].min
    end

    # The Tracks of the aircraft around, not asked for again when they are of
    # after the range, or recent.
    def around(range, now)
      return @snapshot.tracks if @snapshot && (@snapshot.at >= range.end.to_f || recent?(@snapshot))

      radius = ((@region.radius_km + Region::ROUNDING_KM) / KM_PER_NMI).ceil.clamp(1, FARTHEST_NMI)
      @snapshot = Snapshot.new(tracks: Readsb.snapshot(@api.point(@region.lat, @region.lon, radius)), at: now)
      @snapshot.tracks
    end

    # The whole Track of one of the aircraft around, or nil.
    def follow(last, range, now)
      hex = last.aircraft.hex
      trace = @traces[hex]
      trace = @traces[hex] = ask(hex, trace&.track, now) unless trace && enough?(trace, range)
      join(trace.track, last.fixes.first) if trace.track
    end

    def enough?(trace, range) = trace.at >= range.end.to_f + LATE || recent?(trace)

    # Whether it was got not longer than the interval before this question,
    # or since it was first halted.
    def recent?(got) = got.at > @begun - interval

    # A trace goes on the one before, whose points may have left it. The times
    # of the same point differ by the rounding.
    def ask(hex, before, now)
      json = @api.recent(hex) or return Trace.new(track: before, at: now)
      track = Readsb.trace(json)
      earlier = before&.fixes.to_a.select { |fix| track.empty? || fix.time < track.fixes.first.time - 0.5 }
      Trace.new(track: Track.new(aircraft: track.aircraft, fixes: earlier + track.fixes), at: now)
    end

    # With the last position if it is newer, and its callsign if there is none.
    def join(track, fix)
      fixes = track.fixes
      return if fixes.empty?

      fixes = [*fixes, fix] if fix.time > fixes.last.time + 1
      fixes = [*fixes[..-2], fixes.last.with(callsign: fix.callsign)] if fixes.none?(&:callsign)
      Track.new(aircraft: track.aircraft, fixes:, reach: REACH)
    end

    def correction(around, tracks)
      followed = tracks.to_h { |track| [track.aircraft.hex, true] }
      AltitudeCorrection.new(tracks + around.reject { |track| followed[track.aircraft.hex] })
    end
  end
end
