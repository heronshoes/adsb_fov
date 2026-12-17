# frozen_string_literal: true

module AdsbFov
  # The Fixes of one aircraft in the order of time, and its State at any time
  # between them, by cubic Hermite interpolation of the position and the
  # velocity in the Earth-fixed frame.
  #
  #   track.at(time) # => State, or nil
  #
  # There is no State outside the fixes, between fixes more than MAX_GAP
  # apart, on the ground, or where the altitude is not known.
  class Track
    MAX_GAP = 60.0 # s
    # The velocity is taken from the positions this many fixes before and
    # after, not more than REACH seconds away, where it is not reported, and
    # always for MLAT, which reports none and whose own estimate is rough.
    AROUND = 3
    REACH = 60.0

    attr_reader :aircraft, :fixes

    # +fixes+ of the same time as one before are left out.
    def initialize(aircraft:, fixes:)
      @aircraft = aircraft
      @fixes = fixes.sort_by.with_index { |fix, i| [fix.time, i] }.uniq(&:time).freeze
      freeze
    end

    def empty? = fixes.empty?

    # The State at +time+ (a Time), or nil.
    def at(time)
      seconds = time.to_f
      index = index_before(seconds)
      state(time, index, seconds) if index && joined?(*fixes[index, 2])
    end

    # The callsign at +seconds+ (Unix time): the last one reported until
    # then, or the first one after it.
    def callsign_at(seconds)
      after = fixes.bsearch_index { |fix| fix.time > seconds } || fixes.size
      (after - 1).downto(0) { |i| return fixes[i].callsign if fixes[i].callsign }
      (after...fixes.size).each { |i| return fixes[i].callsign if fixes[i].callsign }
      nil
    end

    # The track with each fix replaced by what the block gives for it.
    def map_fixes(&) = self.class.new(aircraft:, fixes: fixes.map(&))

    # The track of the fixes between two Unix times, the first one with the
    # callsign known then.
    def slice(from, to)
      kept = fixes.select { |fix| fix.time.between?(from, to) }
      kept[0] = kept[0].with(callsign: callsign_at(kept[0].time)) unless kept.empty?
      self.class.new(aircraft:, fixes: kept)
    end

    def inspect = "#<#{self.class} #{aircraft.hex} #{fixes.size} fixes>"

    private

    # The index of the last fix at or before +seconds+ that has one after it.
    def index_before(seconds)
      return if fixes.size < 2 || seconds < fixes.first.time || seconds > fixes.last.time

      after = fixes.bsearch_index { |fix| fix.time > seconds } || (fixes.size - 1)
      after - 1
    end

    # Whether the aircraft is followed from the fix +one+ to the next, +other+.
    def joined?(one, other)
      other.time - one.time <= MAX_GAP && [one, other].all? { |fix| fix.altitude_m && !fix.on_ground? }
    end

    def state(time, index, seconds)
      between = fixes[index, 2]
      step = between[1].time - between[0].time
      fraction = (seconds - between[0].time) / step
      position, velocity = Hermite.interpolate(node(index) + node(index + 1), step, fraction)
      State.new(time:, position:, velocity:, altitude_m: altitude(between, fraction),
                ground_speed: ground_speed(velocity, between[0]), callsign: callsign_at(seconds),
                source: between[fraction.round].source, altitude_source: altitude_source(between),
                fix_age: [fraction, 1 - fraction].min * step)
    end

    def altitude(between, fraction)
      from, to = between.map(&:altitude_m)
      from + (to - from) * fraction
    end

    def altitude_source(between)
      between.all? { |fix| fix.altitude_source == :geometric } ? :geometric : :corrected
    end

    # The speed along the ground at +fix+.
    def ground_speed(velocity, fix)
      east, north, = WGS84.local_axes(fix.lat, fix.lon)
      Math.hypot(Vector3.dot(velocity, east), Vector3.dot(velocity, north))
    end

    # The position and the velocity at a fix.
    def node(index) = [fixes[index].ecef_m, velocity(index)]

    # The velocity [m/s] at a fix in the Earth-fixed frame.
    def velocity(index)
      fix = fixes[index]
      return velocity_around(index) unless fix.speed && fix.track_deg && fix.vertical_rate && fix.source != :mlat

      axes = WGS84.local_axes(fix.lat, fix.lon)
      along = fix.track_deg * DEG2RAD
      Vector3.combine(axes, [fix.speed * Math.sin(along), fix.speed * Math.cos(along), fix.vertical_rate])
    end

    # The mean velocity between the fixes around the one at +index+, all of
    # them joined.
    def velocity_around(index)
      first = reach(index, -1)
      last = reach(index, 1)
      Vector3.scale(Vector3.sub(fixes[last].ecef_m, fixes[first].ecef_m), 1.0 / (fixes[last].time - fixes[first].time))
    end

    def reach(index, way)
      AROUND.times.inject(index) do |i, _|
        other = i + way
        break i if other.negative? || other >= fixes.size
        break i unless joined?(*[fixes[i], fixes[other]].minmax_by(&:time))
        break i if (fixes[other].time - fixes[index].time).abs > REACH

        other
      end
    end
  end
end
