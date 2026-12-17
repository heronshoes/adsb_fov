# frozen_string_literal: true

module AdsbFov
  # Operations on vectors kept as arrays of 3 Floats.
  module Vector3
    module_function

    def dot(a, b) = a[0] * b[0] + a[1] * b[1] + a[2] * b[2]
    def add(a, b) = [a[0] + b[0], a[1] + b[1], a[2] + b[2]]
    def sub(a, b) = [a[0] - b[0], a[1] - b[1], a[2] - b[2]]
    def scale(a, k) = [a[0] * k, a[1] * k, a[2] * k]
    def norm(a) = Math.sqrt(dot(a, a))

    # The unit vector toward an azimuth and an elevation [deg] in the
    # east-north-up frame.
    def from_az_el(az_deg, el_deg)
      across = Math.cos(el_deg * DEG2RAD)
      [across * Math.sin(az_deg * DEG2RAD), across * Math.cos(az_deg * DEG2RAD), Math.sin(el_deg * DEG2RAD)]
    end

    # The angle between two unit vectors [deg].
    def angle(a, b) = 2 * Math.asin((norm(sub(a, b)) / 2).clamp(0.0, 1.0)) * RAD2DEG

    # The sum of +vectors+, each times its weight.
    def combine(vectors, weights)
      vectors.zip(weights).map { |vector, weight| scale(vector, weight) }.reduce { |a, b| add(a, b) }
    end
  end
end
