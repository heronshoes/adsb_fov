# frozen_string_literal: true

module AdsbFov
  # The atmospheric refraction of something within the atmosphere.
  #
  # A camera is calibrated by the stars, whose light passes the whole
  # atmosphere. That of an aircraft passes only the part below it and is bent
  # less: by the share 1 - (1 - exp(-x)) / x of the refraction of a star,
  # where x is the height over the scale height (a flat atmosphere whose
  # density falls exponentially); 0.42 at 10 km.
  #
  # The refraction of a star is by the formulas of Duffett-Smith and Zwart,
  # "Practical Astronomy with your Calculator or Spreadsheet", ch. 37, as in
  # sat_fov, for 10 degC and the standard pressure at the sea level.
  module Refraction
    SCALE_HEIGHT_M = 8_400.0
    PRESSURE_HPA = 1013.25
    TEMPERATURE_K = 283.15
    LIMIT_DEG = -1.0

    module_function

    # The refraction [deg] at the geometric elevation +el_deg+ of something
    # +height_m+ above the observer.
    def angle(el_deg, height_m) = of_star(el_deg) * share(height_m)

    def of_star(el_deg)
      return 0.0 if el_deg <= LIMIT_DEG
      return 0.00452 * PRESSURE_HPA * Math.tan((90 - el_deg) * DEG2RAD) / TEMPERATURE_K if el_deg > 15

      PRESSURE_HPA * (0.1594 + 0.0196 * el_deg + 0.00002 * el_deg**2) /
        (TEMPERATURE_K * (1 + 0.505 * el_deg + 0.0845 * el_deg**2))
    end

    def share(height_m)
      x = height_m / SCALE_HEIGHT_M
      x < 1e-6 ? 0.0 : 1 - (1 - Math.exp(-x)) / x
    end
  end
end
