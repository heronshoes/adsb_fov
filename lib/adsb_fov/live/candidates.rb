# frozen_string_literal: true

module AdsbFov
  class Live
    # Tells which of the aircraft around may have been on the image, from the
    # last position and velocity of each, to ask for the traces of few.
    class Candidates
      # An aircraft that turns or climbs is off the straight line after a time
      # t by not more than TURN t^2, and not more than FASTEST t. By this
      # none of 609 was missed a minute later, on three evenings of 2026-12.
      TURN_KM_S2 = 0.0005
      FASTEST_KM_S = 0.3
      STEP = 1.0 # s

      def initialize(view, min_elevation_deg:, max_range_km:)
        @view = view
        @min_elevation_deg = min_elevation_deg
        @max_range_km = max_range_km || Float::INFINITY
        freeze
      end

      # Those of +tracks+ (Readsb.snapshot) that may have been on the image
      # within +range+ (of Times), and have an address to ask by.
      def of(tracks, range)
        correction = AltitudeCorrection.new(tracks)
        from = range.begin.to_f
        to = range.end.to_f
        times = [*from.step(to, STEP), to]
        tracks.select do |track|
          fix = correction.apply(track).fixes.first
          next if fix.on_ground? || fix.altitude_m.nil? || !track.aircraft.hex.match?(Sources::Api::ADDRESS)

          times.any? { |time| maybe_seen?(fix, time - fix.time) }
        end
      end

      private

      # Whether the aircraft of +fix+ may be on the image +seconds+ later.
      def maybe_seen?(fix, seconds)
        velocity = fix.velocity
        straight = velocity ? Vector3.combine([fix.ecef_m, velocity], [1.0, seconds]) : fix.ecef_m
        off = [FASTEST_KM_S * seconds.abs, velocity ? TURN_KM_S2 * seconds**2 : Float::INFINITY].min
        direction = @view.observer.direction(straight)
        return false if direction.range_km > @max_range_km + off

        angle = Math.atan2(off, direction.range_km) * RAD2DEG
        direction.el_deg + angle + View::MARGIN_DEG >= @min_elevation_deg && @view.near?(direction, angle)
      end
    end
    private_constant :Candidates
  end
end
