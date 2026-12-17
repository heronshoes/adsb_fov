# frozen_string_literal: true

module AdsbFov
  # The methods of anything with az_deg, el_deg, az_rate and el_rate (the
  # rates may be nil): Direction and Position.
  module Bearing
    # Angular speed on the sky [deg/s], or nil without the rates.
    def angular_speed
      return nil unless az_rate && el_rate

      Math.hypot(az_rate * Math.cos(el_deg * DEG2RAD), el_rate)
    end

    # Unit vector toward the direction in the east-north-up frame.
    def unit_vector = Vector3.from_az_el(az_deg, el_deg)
  end

  # Direction of an aircraft seen from an observer.
  #
  # az_deg   :: azimuth, north 0 deg, east 90 deg [deg]
  # el_deg   :: elevation [deg]
  # range_km :: distance from the observer [km]
  # az_rate  :: rate of the azimuth [deg/s], or nil
  # el_rate  :: rate of the elevation [deg/s], or nil
  Direction = Data.define(:az_deg, :el_deg, :range_km, :az_rate, :el_rate) do
    def initialize(az_rate: nil, el_rate: nil, **)
      super
    end

    include Bearing
  end
end
