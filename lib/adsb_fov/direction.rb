# frozen_string_literal: true

module AdsbFov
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

    # Angular speed on the sky [deg/s], or nil without the rates.
    def angular_speed
      return nil unless az_rate && el_rate

      Math.hypot(az_rate * Math.cos(el_deg * DEG2RAD), el_rate)
    end
  end
end
