# frozen_string_literal: true

require_relative "adsb_fov/version"

# Finds the aircraft in the field of view of a fixed camera from ADS-B data.
module AdsbFov
  class Error < StandardError; end
end
