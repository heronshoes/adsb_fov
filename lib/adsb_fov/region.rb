# frozen_string_literal: true

module AdsbFov
  # A circle about an observer, to keep the traces near it. The center is
  # rounded to 0.1 deg, so that it does not tell the place of the observer
  # in the names of files or in queries; the circle is larger by as much.
  class Region
    KM_PER_DEG = 111.2
    ROUNDING_KM = 8.0 # half the diagonal of 0.1 by 0.1 deg

    attr_reader :lat, :lon, :radius_km

    def initialize(observer, radius_km:)
      @lat = observer.latitude_deg.round(1)
      @lon = observer.longitude_deg.round(1)
      @radius_km = radius_km
      @reach_deg = (radius_km + ROUNDING_KM) / KM_PER_DEG
      @per_lon = Math.cos(@lat * DEG2RAD)
      raise ArgumentError, "too near a pole for the radius" if @lat.abs + @reach_deg > 85

      @lon_reach_deg = @reach_deg / Math.cos((@lat.abs + @reach_deg) * DEG2RAD)
      @pattern = pattern
      freeze
    end

    # e.g. "N35.7_E139.8_150km"
    def name
      format("%<ns>s%<lat>.1f_%<ew>s%<lon>.1f_%<radius>dkm", ns: lat.negative? ? "S" : "N", lat: lat.abs,
                                                             ew: lon.negative? ? "W" : "E", lon: lon.abs,
                                                             radius: radius_km)
    end

    # Whether the place is in the circle, on a plane about its center.
    def include?(lat, lon)
      north = lat - @lat
      return false if north.abs > @reach_deg

      east = (lon - @lon + 180) % 360 - 180
      Math.hypot(north, east * @per_lon) <= @reach_deg
    end

    # Whether the JSON of a trace may have a point here: false for most of
    # the traces of the world, in a fraction of the time of parsing them.
    def maybe_in?(json) = json.match?(@pattern)

    # The document (Hash) of a trace of readsb with only its points here, or
    # nil if there are none. The callsign, reported only now and then, is
    # given to the first point of each visit.
    def clip(document)
      callsign = nil
      inside = false
      points = document.fetch("trace").filter_map do |point|
        callsign = point[8]["flight"] if point[8]&.key?("flight")
        was_inside = inside
        next unless (inside = include?(point[1], point[2]))

        was_inside ? point : with_callsign(point, callsign)
      end
      document.merge("trace" => points) unless points.empty?
    end

    private

    def with_callsign(point, callsign)
      return point if callsign.nil? || point[8]&.key?("flight")

      point.dup.tap { |copy| copy[8] = (point[8] || {}).merge("flight" => callsign) }
    end

    # "[OFFSET,LAT,LON," with the whole degrees of the latitudes and the
    # longitudes. Beginning at the bracket makes it 8 times as fast.
    def pattern
      lats = whole_degrees(@lat - @reach_deg, @lat + @reach_deg)
      lons = whole_degrees(@lon - @lon_reach_deg, @lon + @lon_reach_deg)
      /\[[\d.]+,\s*(?:#{lats})(?:\.\d*)?,\s*(?:#{lons})(?:\.\d*)?,/
    end

    # The degrees before the point, as written: "-0" and "0" apart.
    def whole_degrees(from, to)
      degrees = (from.floor..to.floor).map { |degree| (degree + 180) % 360 - 180 }.uniq
      written = degrees.flat_map { |degree| degree.negative? ? ["-#{-degree - 1}", degree.to_s] : [degree.to_s] }
      [*written, "180"].uniq.join("|")
    end
  end
end
