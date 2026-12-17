# frozen_string_literal: true

module AdsbFov
  # How an aircraft is seen at a time.
  #
  # time            :: Time
  # aircraft        :: Aircraft
  # callsign        :: e.g. "ANA891", or nil
  # pixel           :: [x, y] on the image, or nil off the image
  # az_deg          :: azimuth, north 0 deg, east 90 deg [deg]
  # el_deg          :: apparent elevation (refraction included) [deg]
  # range_km        :: distance from the observer [km]
  # az_rate         :: rate of the azimuth [deg/s]
  # el_rate         :: rate of the elevation (geometric) [deg/s]
  # altitude_m      :: height above the ellipsoid [m]
  # ground_speed    :: [m/s]
  # source          :: :adsb, :mlat or another kind of the position
  # altitude_source :: :geometric, :corrected or :estimated (Fix)
  # fix_age         :: time to the nearer reported position [s]
  # extrapolated    :: whether it is after the last reported position (Live)
  # error_deg       :: how far off the direction may be (Uncertainty) [deg]
  Position = Data.define(:time, :aircraft, :callsign, :pixel, :az_deg, :el_deg, :range_km, :az_rate, :el_rate,
                         :altitude_m, :ground_speed, :source, :altitude_source, :fix_age, :extrapolated,
                         :error_deg) do
    include Bearing

    def on_image? = !pixel.nil?
    def extrapolated? = extrapolated
  end
end
