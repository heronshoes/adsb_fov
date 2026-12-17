# frozen_string_literal: true

module AdsbFov
  # How far off the direction of a State may be: about 9 in 10 are within.
  #
  # The errors [m] were measured on the aircraft within 150 km of a place in Japan on
  # 2026-12-04, except that of the ADS-B positions, which is a guess from
  # their stated accuracy. The delay of the positions, up to 1 s or so
  # along the track, is not counted.
  module Uncertainty
    HORIZONTAL_M = { adsb: 30.0 }.tap { |errors| errors.default = 300.0 }.freeze # MLAT and what is not known
    # What is added for each second after the last position: 9 in 10 were
    # within 71 m after 5 s, 153 m after 10 s and 266 m after 20 s, on 11 days.
    EXTRAPOLATED_M_PER_S = 15.0
    VERTICAL_M = { geometric: 15.0, corrected: 20.0, estimated: 55.0 }.freeze

    module_function

    # [deg], seen at +direction+ (Direction).
    def angle(state, direction)
      up = VERTICAL_M.fetch(state.altitude_source) * Math.cos(direction.el_deg * DEG2RAD)
      gone = state.extrapolated? ? EXTRAPOLATED_M_PER_S * state.fix_age : 0.0
      Math.atan2(Vector3.norm([HORIZONTAL_M[state.source], up, gone]), direction.range_km * 1000) * RAD2DEG
    end
  end
end
