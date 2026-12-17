# frozen_string_literal: true

require "test_helper"
require "json"

class RegionTest < Test::Unit::TestCase
  def region(lat, lon, radius_km = 150)
    AdsbFov::Region.new(AdsbFov::Observer.new(lat:, lon:, elevation_m: 0, geoid_m: 0), radius_km:)
  end

  test "the name has the place rounded only" do
    assert_equal("N35.7_E139.8_150km", region(35.6812, 139.7671).name)
    assert_equal("S33.9_W70.1_80km", region(-33.912, -70.06, 80).name)
  end

  test "places within the radius of the observer are in, wherever it is within the rounding" do
    r = region(35.6501, 139.8499)
    assert_true(r.include?(35.6501 + 149 / 111.2, 139.8499))
    assert_true(r.include?(35.6501, 139.8499 + 149 / 111.2 / Math.cos(35.65 * AdsbFov::DEG2RAD)))
    assert_false(r.include?(35.65 + 1.5, 139.85))
    assert_true(region(10, 179.9).include?(10, -179.9))
    assert_raise(ArgumentError) { region(84.5, 0) }
  end

  test "no trace with a point inside is passed over by the pattern" do
    random = Random.new(1)
    [[35.7, 139.8], [0.2, 0.3], [-0.4, -0.2], [-33.9, 179.6], [51.5, -179.9], [64.1, -21.9]].each do |lat, lon|
      r = region(lat, lon)
      inside = Array.new(3000) { [lat + random.rand(-1.6..1.6), (lon + random.rand(-4.0..4.0) + 180) % 360 - 180] }
                    .select { |place| r.include?(*place) }
      assert_operator(inside.size, :>, 500)
      inside.each do |y, x|
        assert_true(r.maybe_in?(format("[1.5,%<y>.6f,%<x>.6f,1000]", y:, x:)), "#{y}, #{x}")
        assert_true(r.maybe_in?("[1.5,#{y.truncate},#{x.truncate},1000]"))
      end
      assert_false(r.maybe_in?("[1.5,#{lat.positive? ? lat - 10 : lat + 10},#{lon},1000]"))
    end
  end

  test "clips a trace and gives each visit its callsign" do
    point = ->(offset, lat, details = nil) { [offset, lat, 139.8, 10_000, 400, 0, 0, 0, details] }
    trace = [point[0, 30.0, { "flight" => "ONE1    " }], point[1, 35.5], point[2, 35.6], point[3, 40.0],
             point[4, 40.1, { "flight" => "TWO2    " }], point[5, 35.6, { "squawk" => "1200" }]]
    clipped = region(35.7, 139.8).clip({ "icao" => "abc123", "trace" => trace })
    assert_equal([1, 2, 5], clipped["trace"].map(&:first))
    assert_equal([{ "flight" => "ONE1    " }, nil, { "squawk" => "1200", "flight" => "TWO2    " }],
                 clipped["trace"].map { |p| p[8] })
    assert_equal("abc123", clipped["icao"])
    assert_nil(trace[1][8]) # the original is left as it was
    assert_nil(region(-35.7, 139.8).clip({ "trace" => trace }))
  end
end
