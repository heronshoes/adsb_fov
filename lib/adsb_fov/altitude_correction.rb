# frozen_string_literal: true

module AdsbFov
  # Gives the fixes without a geometric altitude one made from their pressure
  # altitude, which is off it by the weather of the day (100 to 350 m in the
  # night of 2026-12-04).
  #
  # The difference is that of the aircraft itself when it reported both not
  # more than OWN_REACH seconds away, or the median of the other aircraft
  # about the same altitude and time.
  #
  #   correction = AdsbFov::AltitudeCorrection.new(tracks)
  #   correction.apply(track) # => Track
  class AltitudeCorrection
    OWN_REACH = 300.0 # s
    LAYER_M = 1000.0
    PERIOD = 10_800.0 # s
    # Aircraft needed for the median of a layer and a period.
    AT_LEAST = 3

    # +tracks+ are those of the region, the more the better.
    def initialize(tracks)
      @differences = medians(tracks)
      freeze
    end

    # The Track with the altitudes filled in; a fix stays without one where
    # nothing is known about its altitude and time.
    def apply(track)
      return track if track.fixes.all?(&:altitude_m)

      reported = track.fixes.select(&:altitude_difference)
      track.map_fixes { |fix| fix.altitude_m || fix.pressure_altitude_m.nil? ? fix : fill(fix, reported) }
    end

    private

    def fill(fix, reported)
      difference = own(reported, fix.time)
      altitude_source = difference ? :corrected : :estimated
      difference ||= around(fix)
      difference ? fix.with(altitude_m: fix.pressure_altitude_m + difference, altitude_source:) : fix
    end

    # {[layer, period] => the median of the aircraft there}, an aircraft
    # counting once (by the median of its own).
    def medians(tracks)
      tracks.flat_map { |track| medians_of(track).to_a }.group_by(&:first)
            .select { |_, found| found.size >= AT_LEAST }
            .transform_values { |found| median(found.map(&:last)) }
    end

    def medians_of(track)
      track.fixes.select(&:altitude_difference).group_by { |fix| [layer(fix), period(fix)] }
           .transform_values { |fixes| median(fixes.map(&:altitude_difference)) }
    end

    def layer(fix) = (fix.pressure_altitude_m / LAYER_M).floor
    def period(fix) = (fix.time / PERIOD).floor

    # The difference of the fix of +reported+ (in the order of time) nearest
    # to +time+.
    def own(reported, time)
      after = reported.bsearch_index { |fix| fix.time >= time } || reported.size
      nearest = reported[[after - 1, 0].max..after].min_by { |fix| (fix.time - time).abs }
      nearest.altitude_difference if nearest && (nearest.time - time).abs <= OWN_REACH
    end

    # The median at the layer and the period of +fix+, or of the layers next
    # to it, or of the periods next to it.
    def around(fix)
      [[0, 0], [-1, 0], [1, 0], [0, -1], [0, 1]].each do |up, later|
        found = @differences[[layer(fix) + up, period(fix) + later]]
        return found if found
      end
      nil
    end

    def median(values)
      sorted = values.sort
      middle = sorted.size / 2
      sorted.size.odd? ? sorted[middle] : (sorted[middle - 1] + sorted[middle]) / 2.0
    end
  end
end
