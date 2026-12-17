# frozen_string_literal: true

require "test_helper"

class AltitudeCorrectionTest < Test::Unit::TestCase
  START = 1_800_003_600.0

  def fix(seconds, pressure, difference = nil)
    AdsbFov::Fix.new(time: START + seconds, lat: 35.68, lon: 139.77, pressure_altitude_m: pressure,
                     altitude_m: difference && pressure + difference)
  end

  def track(*fixes) = AdsbFov::Track.new(aircraft: AdsbFov::Aircraft.new(hex: "abc123"), fixes:)

  def others = [200.0, 210.0, 400.0].map { |difference| track(*Array.new(5) { |i| fix(i, 9500.0, difference) }) }

  def corrected(*fixes, around: others)
    AdsbFov::AltitudeCorrection.new(around).apply(track(*fixes)).fixes
  end

  test "the aircraft's own difference comes first" do
    fixes = corrected(fix(0, 9500.0, 150.0), fix(100, 9600.0), fix(500, 9600.0))
    assert_equal([9650.0, 9750.0, 9810.0], fixes.map(&:altitude_m))
    assert_equal(%i[geometric corrected estimated], fixes.map(&:altitude_source))
  end

  test "the median of the others about the altitude" do
    assert_equal([9710.0], corrected(fix(0, 9500.0)).map(&:altitude_m))
    assert_equal([10_710.0], corrected(fix(0, 10_500.0)).map(&:altitude_m)) # the layer below
  end

  test "nothing is made up where nothing is known" do
    assert_equal([nil], corrected(fix(0, 2000.0)).map(&:altitude_m))
    assert_equal([nil], corrected(fix(0, 9500.0), around: others.first(2)).map(&:altitude_m))
    assert_equal([nil], corrected(fix(0, nil)).map(&:altitude_m))
  end
end
