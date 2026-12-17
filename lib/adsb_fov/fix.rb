# frozen_string_literal: true

module AdsbFov
  # One reported position of an aircraft, in SI units. The values but the
  # time and the place may be nil.
  #
  # time                :: Unix time [s], a Float
  # lat, lon            :: [deg]
  # altitude_m          :: height above the ellipsoid [m]
  # altitude_source     :: :geometric as reported, or made from the pressure
  #                        altitude (AltitudeCorrection) by what the aircraft
  #                        itself reported (:corrected) or by the others
  #                        (:estimated), or nil
  # pressure_altitude_m :: altitude of the standard atmosphere [m]
  # speed               :: ground speed [m/s]
  # track_deg           :: direction of the motion, from the true north [deg]
  # vertical_rate       :: [m/s]
  # source              :: :adsb, :mlat or another kind (Readsb)
  # callsign            :: where it is reported with the position
  # on_ground           :: whether the aircraft is on the ground
  Fix = Data.define(:time, :lat, :lon, :altitude_m, :altitude_source, :pressure_altitude_m, :speed, :track_deg,
                    :vertical_rate, :source, :callsign, :on_ground) do
    def initialize(time:, lat:, lon:, altitude_m: nil, altitude_source: altitude_m && :geometric,
                   pressure_altitude_m: nil, speed: nil, track_deg: nil, vertical_rate: nil, source: :adsb,
                   callsign: nil, on_ground: false)
      super
    end

    def on_ground? = on_ground

    # Geometric less pressure altitude [m], nil unless both are reported.
    def altitude_difference
      altitude_m - pressure_altitude_m if altitude_source == :geometric && pressure_altitude_m
    end

    def ecef_m = WGS84.ecef(lat, lon, altitude_m)

    # The reported velocity [m/s] in the Earth-fixed frame, or nil.
    def velocity
      return unless speed && track_deg && vertical_rate

      along = track_deg * DEG2RAD
      Vector3.combine(WGS84.local_axes(lat, lon), [speed * Math.sin(along), speed * Math.cos(along), vertical_rate])
    end
  end
end
