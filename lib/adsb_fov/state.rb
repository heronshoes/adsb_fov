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
  # altitude_source :: of the fixes on both sides: :corrected if either is
  # fix_age         :: time to the nearer fix [s]
  State = Data.define(:time, :position, :velocity, :altitude_m, :ground_speed, :callsign, :source, :altitude_source,
                      :fix_age)
end
