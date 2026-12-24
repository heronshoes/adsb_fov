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
require_relative "adsb_fov/hermite"
require_relative "adsb_fov/direction"
require_relative "adsb_fov/observer"
require_relative "adsb_fov/aircraft"
require_relative "adsb_fov/fix"
require_relative "adsb_fov/state"
require_relative "adsb_fov/track"
require_relative "adsb_fov/altitude_correction"
require_relative "adsb_fov/readsb"
require_relative "adsb_fov/region"
require_relative "adsb_fov/sources/http"
require_relative "adsb_fov/sources/download"
require_relative "adsb_fov/sources/chunk_io"
require_relative "adsb_fov/sources/archive"
require_relative "adsb_fov/sources/day_count"
require_relative "adsb_fov/sources/servers"
require_relative "adsb_fov/sources/api"
require_relative "adsb_fov/track_store"
require_relative "adsb_fov/refraction"
require_relative "adsb_fov/uncertainty"
require_relative "adsb_fov/position"
require_relative "adsb_fov/view"
require_relative "adsb_fov/pass"
require_relative "adsb_fov/search"
require_relative "adsb_fov/finder"
require_relative "adsb_fov/live"
require_relative "adsb_fov/live/candidates"
