# frozen_string_literal: true

module AdsbFov
  # Cubic Hermite interpolation of a position from the positions and the
  # velocities at two nodes.
  module Hermite
    module_function

    # The position and the velocity at the fraction +s+ (0 to 1) of the
    # +step+ seconds between two nodes. +nodes+ are the position and the
    # velocity at the first and those at the second.
    def interpolate(nodes, step, s)
      [Vector3.combine(nodes, position_weights(step, s)), Vector3.combine(nodes, velocity_weights(step, s))]
    end

    def position_weights(step, s)
      s2 = s * s
      s3 = s2 * s
      [2 * s3 - 3 * s2 + 1, (s3 - 2 * s2 + s) * step, -2 * s3 + 3 * s2, (s3 - s2) * step]
    end

    # The derivatives of the weights of the position in time.
    def velocity_weights(step, s)
      s2 = s * s
      [(6 * s2 - 6 * s) / step, 3 * s2 - 4 * s + 1, (-6 * s2 + 6 * s) / step, 3 * s2 - 2 * s]
    end
    private_class_method :position_weights, :velocity_weights
  end
end
