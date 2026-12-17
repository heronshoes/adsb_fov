# frozen_string_literal: true

module AdsbFov
  # The Fixes of one aircraft in the order of time, and its State at any time
  # between them, by cubic Hermite interpolation of the position and the
  # velocity in the Earth-fixed frame.
  #
  #   track.at(time) # => State, or nil
  #
  # There is no State outside the fixes, between fixes more than MAX_GAP
  # apart, on the ground, or where the altitude is not known. With a +reach+,
  # the aircraft goes straight on for so long [s] after the last fix.
  class Track
    MAX_GAP = 60.0 # s
    # The velocity is taken from the positions this many fixes before and
    # after, not more than REACH seconds away, where it is not reported, and
    # always for MLAT, which reports none and whose own estimate is rough.
    AROUND = 3
    REACH = 60.0
    ROUNDING = 1e-5 # s
    # From the surest.
    ALTITUDE_SOURCES = %i[geometric corrected estimated].freeze

    attr_reader :aircraft, :fixes, :reach

    # +fixes+ of the same time as one before are left out.
    def initialize(aircraft:, fixes:, reach: 0.0)
      @aircraft = aircraft
      @reach = reach
      @fixes = fixes.sort_by.with_index { |fix, i| [fix.time, i] }.uniq(&:time).freeze
      freeze
    end

    def empty? = fixes.empty?

    # The State at +time+ (a Time), or nil.
    def at(time)
      seconds = time.to_f
      index = joined_index(seconds)
      return state(time, index, seconds) if index

      beyond(time, seconds) if reach.positive? && !empty? && seconds.between?(fixes.last.time, finish + ROUNDING)
    end

    # The ranges of Unix time in which there is a State, in order.
    def spans
      fixes.slice_when { |one, other| !joined?(one, other) }.filter_map do |joined|
        to = joined.last.equal?(fixes.last) ? finish : joined.last.time
        joined.first.time..to if to > joined.first.time
      end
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
    def map_fixes(&) = self.class.new(aircraft:, fixes: fixes.map(&), reach:)

    # The track of the fixes between two Unix times, the first one with the
    # callsign known then.
    def slice(from, to)
      kept = fixes.select { |fix| fix.time.between?(from, to) }
      kept[0] = kept[0].with(callsign: callsign_at(kept[0].time)) unless kept.empty?
      self.class.new(aircraft:, fixes: kept, reach: kept.last.equal?(fixes.last) ? reach : 0.0)
    end

    def inspect = "#<#{self.class} #{aircraft.hex} #{fixes.size} fixes>"

    private

    # The Unix time until which there may be a State.
    def finish
      last = fixes.last
      last.time + (followed?(last) && velocity(fixes.size - 1) ? reach : 0.0)
    end

    def followed?(fix) = fix.altitude_m && !fix.on_ground?

    # The State at +seconds+ after the last fix.
    def beyond(time, seconds)
      fix = fixes.last
      return unless followed?(fix) && (velocity = velocity(fixes.size - 1))

      age = seconds - fix.time
      up = Vector3.dot(velocity, WGS84.local_axes(fix.lat, fix.lon)[2])
      State.new(time:, position: Vector3.combine([fix.ecef_m, velocity], [1.0, age]), velocity:,
                altitude_m: fix.altitude_m + up * age, ground_speed: ground_speed(velocity, fix),
                callsign: callsign_at(seconds), source: fix.source, altitude_source: fix.altitude_source,
                fix_age: age, extrapolated: true)
    end

    # The index of the first of the two joined fixes around +seconds+, or
    # nil. At a fix (to the rounding of a Time) either side of it will do.
    def joined_index(seconds)
      after = fixes.bsearch_index { |fix| fix.time > seconds } || fixes.size
      [after - 1, after - 2, after].find do |index|
        one, other = fixes[index, 2] unless index.negative?
        other && seconds.between?(one.time - ROUNDING, other.time + ROUNDING) && joined?(one, other)
      end
    end

    # Whether the aircraft is followed from the fix +one+ to the next, +other+.
    def joined?(one, other)
      other.time - one.time <= MAX_GAP && followed?(one) && followed?(other)
    end

    def state(time, index, seconds)
      between = fixes[index, 2]
      step = between[1].time - between[0].time
      fraction = ((seconds - between[0].time) / step).clamp(0.0, 1.0)
      position, velocity = Hermite.interpolate(node(index) + node(index + 1), step, fraction)
      State.new(time:, position:, velocity:, altitude_m: altitude(between, fraction),
                ground_speed: ground_speed(velocity, between[0]), callsign: callsign_at(seconds),
                source: between[fraction.round].source, altitude_source: altitude_source(between),
                fix_age: [fraction, 1 - fraction].min * step, extrapolated: false)
    end

    def altitude(between, fraction)
      from, to = between.map(&:altitude_m)
      from + (to - from) * fraction
    end

    def altitude_source(between) = between.map(&:altitude_source).max_by { |source| ALTITUDE_SOURCES.index(source) }

    # The speed along the ground at +fix+.
    def ground_speed(velocity, fix)
      east, north, = WGS84.local_axes(fix.lat, fix.lon)
      Math.hypot(Vector3.dot(velocity, east), Vector3.dot(velocity, north))
    end

    # The position and the velocity at a fix.
    def node(index) = [fixes[index].ecef_m, velocity(index)]

    # The velocity [m/s] at a fix in the Earth-fixed frame, nil if it is not
    # reported and no other fix is joined.
    def velocity(index)
      fix = fixes[index]
      (fix.velocity unless fix.source == :mlat) || velocity_around(index)
    end

    # The mean velocity between the fixes around the one at +index+, all of
    # them joined.
    def velocity_around(index)
      first = farthest(index, -1)
      last = farthest(index, 1)
      return if first == last

      Vector3.scale(Vector3.sub(fixes[last].ecef_m, fixes[first].ecef_m), 1.0 / (fixes[last].time - fixes[first].time))
    end

    def farthest(index, way)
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
