# frozen_string_literal: true

require_relative "adsb_fov/version"

# Finds the aircraft in the field of view of a fixed camera from ADS-B data.
module AdsbFov
  class Error < StandardError; end

  DEG2RAD = Math::PI / 180
  RAD2DEG = 180 / Math::PI
end

require_relative "adsb_fov/vector3"
require_relative "adsb_fov/wgs84"
require_relative "adsb_fov/direction"
require_relative "adsb_fov/observer"
