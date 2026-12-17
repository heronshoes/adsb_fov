# frozen_string_literal: true

module AdsbFov
  # A fixed observing site on the WGS84 ellipsoid.
  #
  #   observer = AdsbFov::Observer.new(lat: 35.68, lon: 139.77, elevation_m: 40, geoid_m: 37)
  #
  # elevation_m :: height above the sea [m], as on maps
  # geoid_m     :: height of the geoid above the ellipsoid there [m]
  #
  # Aircraft report heights above the ellipsoid, and are so near that the
  # geoid counts (37 m around Tokyo: 0.2 deg at 10 km), so it has no default.
  class Observer
    attr_reader :latitude_deg, :longitude_deg, :elevation_m, :geoid_m

    # Position in the Earth-fixed frame (WGS84) [m].
    attr_reader :ecef_m

    def initialize(lat:, lon:, elevation_m:, geoid_m:)
      @latitude_deg = Float(lat)
      @longitude_deg = Float(lon)
      @elevation_m = Float(elevation_m)
      @geoid_m = Float(geoid_m)
      @ecef_m = WGS84.ecef(@latitude_deg, @longitude_deg, height_m).freeze
      @axes = WGS84.local_axes(@latitude_deg, @longitude_deg).each(&:freeze).freeze
      freeze
    end

    # Height above the ellipsoid [m].
    def height_m = elevation_m + geoid_m

    # The east, north and up components of a vector of the Earth-fixed frame.
    def to_enu(vector) = @axes.map { |axis| Vector3.dot(axis, vector) }

    # Geometric Direction (without refraction) of a +position+ [m], with the
    # rates if the +velocity+ [m/s] is given, both in the Earth-fixed frame.
    def direction(position, velocity = nil)
      east, north, up = topocentric = to_enu(Vector3.sub(position, ecef_m))
      range = Vector3.norm(topocentric)
      rates = velocity ? rates(topocentric, to_enu(velocity), range) : {}
      Direction.new(az_deg: (Math.atan2(east, north) * RAD2DEG) % 360.0, el_deg: Math.asin(up / range) * RAD2DEG,
                    range_km: range / 1000.0, **rates)
    end

    # Without the place, so that it does not get into logs.
    def inspect = "#<#{self.class}>"

    private

    def rates(topocentric, velocity, range)
      east, north, up = topocentric
      horizontal2 = east * east + north * north
      range_rate = Vector3.dot(topocentric, velocity) / range
      { az_rate: (velocity[0] * north - east * velocity[1]) / horizontal2 * RAD2DEG,
        el_rate: (velocity[2] * range - up * range_rate) / (range * Math.sqrt(horizontal2)) * RAD2DEG }
    end
  end
end
