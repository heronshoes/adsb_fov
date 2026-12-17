# frozen_string_literal: true

module AdsbFov
  # The WGS84 ellipsoid. Positions are in the Earth-centered, Earth-fixed
  # frame (ECEF) [m]; heights are above the ellipsoid, not above the sea.
  module WGS84
    SEMI_MAJOR_M = 6_378_137.0
    FLATTENING = 1 / 298.257223563
    ECCENTRICITY2 = FLATTENING * (2 - FLATTENING)

    module_function

    # The position [m] at a latitude and a longitude [deg] and a height [m].
    def ecef(lat, lon, height_m)
      sin_lat = Math.sin(lat * DEG2RAD)
      normal = SEMI_MAJOR_M / Math.sqrt(1 - ECCENTRICITY2 * sin_lat**2)
      across = (normal + height_m) * Math.cos(lat * DEG2RAD)
      [across * Math.cos(lon * DEG2RAD), across * Math.sin(lon * DEG2RAD),
       (normal * (1 - ECCENTRICITY2) + height_m) * sin_lat]
    end

    # Unit vectors of east, north and up at a latitude and a longitude [deg].
    def local_axes(lat, lon)
      sin_lat = Math.sin(lat * DEG2RAD)
      cos_lat = Math.cos(lat * DEG2RAD)
      sin_lon = Math.sin(lon * DEG2RAD)
      cos_lon = Math.cos(lon * DEG2RAD)
      [[-sin_lon, cos_lon, 0.0],
       [-sin_lat * cos_lon, -sin_lat * sin_lon, cos_lat],
       [cos_lat * cos_lon, cos_lat * sin_lon, sin_lat]]
    end
  end
end
