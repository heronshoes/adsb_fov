# frozen_string_literal: true

module AdsbFov
  # Looks for the stretches of time in which a Track is on the image of a
  # View, each of one kind: :located, or :unlocated where the error of the
  # position may be more than the limit.
  class Search
    STEP = 1.0 # s, near the image
    EDGE = 0.01 # s, to which the ends are found
    # Faster than any aircraft over the ground [m/s], with the winds and the
    # errors of the positions.
    FASTEST = 500.0

    # +span+ is the range of Unix time, around the stretch, of the states
    # of the track.
    Stretch = Data.define(:kind, :from, :to, :span)

    def initialize(view:, max_error_deg:, min_elevation_deg:, max_range_km:)
      @view = view
      @max_error_deg = max_error_deg
      @min_elevation_deg = min_elevation_deg
      @max_range_km = max_range_km || Float::INFINITY
      freeze
    end

    # The Stretches of +track+ within a range of Unix time, in order.
    def stretches(track, range)
      track.spans.flat_map do |span|
        from = [span.begin, range.begin].max
        to = [span.end, range.end].min
        from < to ? within(track, span, from, to) : []
      end
    end

    # :located, :unlocated, or nil off the image.
    def kind(position)
      return unless position&.on_image? && position.el_deg >= @min_elevation_deg && position.range_km <= @max_range_km

      position.error_deg <= @max_error_deg ? :located : :unlocated
    end

    private

    def within(track, span, from, to)
      runs = walk(track, from, to).slice_when { |one, other| one.last != other.last }.to_a
      changes = runs.each_cons(2).map { |one, other| change(track, one.last.first, other.first.first) }
      runs.zip([from, *changes], [*changes, to]).filter_map do |run, start, finish|
        kind = run.first.last
        Stretch.new(kind:, from: start, to: finish, span:) if kind
      end
    end

    # [[time, kind], ...] from +from+ to +to+, STEP apart near the image.
    # Farther from it, the next time is when the aircraft may come there at
    # the earliest.
    def walk(track, from, to)
      found = []
      time = from
      while time < to
        position = @view.position(track, Time.at(time))
        found << [time, kind(position)]
        time += [STEP, earliest(position)].max
      end
      found << [to, kind(@view.position(track, Time.at(to)))]
    end

    # The time [s] for which an aircraft cannot come into the cone of the
    # view: until it has gone its distance from the side of the cone.
    def earliest(position)
      angle = [@view.angle_off(position), 90.0].min
      position.range_km * 1000 * Math.sin(angle * DEG2RAD) / FASTEST
    end

    # The time of the change of kind between two.
    def change(track, before, after)
      kind = kind(@view.position(track, Time.at(before)))
      while after - before > EDGE
        middle = (before + after) / 2
        kind(@view.position(track, Time.at(middle))) == kind ? before = middle : after = middle
      end
      (before + after) / 2
    end
  end
end
