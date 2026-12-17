# frozen_string_literal: true

module AdsbFov
  # Where an aircraft is at a time, between its Fixes.
  #
  # time            :: Time
  # position        :: [m] in the Earth-fixed frame (WGS84)
  # velocity        :: [m/s] in the same frame
  # altitude_m      :: height above the ellipsoid [m]
  # ground_speed    :: [m/s]
  # callsign        :: or nil
  # source          :: of the fix nearer in time, as in Fix
  # altitude_source :: of the fixes on both sides, the less sure
  # fix_age         :: time to the nearer fix [s]
  # extrapolated    :: whether it is after the last fix (Track#reach)
  State = Data.define(:time, :position, :velocity, :altitude_m, :ground_speed, :callsign, :source, :altitude_source,
                      :fix_age, :extrapolated) do
    def extrapolated? = extrapolated
  end
end
