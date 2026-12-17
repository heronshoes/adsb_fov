# frozen_string_literal: true

require "test_helper"

class RefractionTest < Test::Unit::TestCase
  # The share by following a ray up through thin flat layers: the angle
  # between its first direction and the straight line to where it gets.
  def traced(el_deg, height_m, layers: 20_000)
    ground = 2.8e-4
    index = ->(z) { 1 + ground * Math.exp(-z / AdsbFov::Refraction::SCALE_HEIGHT_M) }
    invariant = index[0] * Math.cos(el_deg * AdsbFov::DEG2RAD)
    step = height_m / layers
    along = Array.new(layers) do |i|
      cos = invariant / index[(i + 0.5) * step]
      step * cos / Math.sqrt(1 - cos**2)
    end.sum
    bent = el_deg * AdsbFov::DEG2RAD - Math.atan2(height_m, along)
    bent / (ground / Math.tan(el_deg * AdsbFov::DEG2RAD))
  end

  test "the share of the refraction of a star agrees with a ray through the layers" do
    [[30, 10_000.0], [60, 3_000.0], [20, 12_000.0]].each do |el_deg, height|
      assert_in_delta(traced(el_deg, height), AdsbFov::Refraction.share(height), 0.005)
    end
  end

  test "a star and the limits" do
    assert_in_delta(0.0279, AdsbFov::Refraction.of_star(30), 0.0005)
    assert_in_delta(0.09, AdsbFov::Refraction.of_star(10), 0.005)
    assert_equal(0.0, AdsbFov::Refraction.angle(30, 0.0))
    assert_equal(0.0, AdsbFov::Refraction.angle(-5, 10_000.0))
  end
end
