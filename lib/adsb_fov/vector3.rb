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

    # The sum of +vectors+, each times its weight.
    def combine(vectors, weights)
      vectors.zip(weights).map { |vector, weight| scale(vector, weight) }.reduce { |a, b| add(a, b) }
    end
  end
end
