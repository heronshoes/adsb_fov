# frozen_string_literal: true

require "test_helper"
require "json"

class ObserverTest < Test::Unit::TestCase
  CASES = JSON.parse(File.read(File.expand_path("fixtures/geodesy/reference.json", __dir__))).fetch("cases")

  def target(one) = AdsbFov::WGS84.ecef(*one["target"].values_at("lat", "lon", "height_m"))

  test "positions agree with PROJ" do
    CASES.each { |one| one["ecef_m"].zip(target(one)) { |expected, got| assert_in_delta(expected, got, 1e-6) } }
  end

  test "directions agree with PROJ" do
    CASES.each do |one|
      lat, lon, height = one["observer"].values_at("lat", "lon", "height_m")
      observer = AdsbFov::Observer.new(lat:, lon:, elevation_m: height - 30, geoid_m: 30)
      direction = observer.direction(target(one))
      assert_in_delta(one["az_deg"], direction.az_deg, 1e-8)
      assert_in_delta(one["el_deg"], direction.el_deg, 1e-8)
      assert_in_delta(one["range_m"] / 1000, direction.range_km, 1e-9)
      assert_nil(direction.angular_speed)
    end
  end

  test "the rates are the differences of the directions" do
    observer = AdsbFov::Observer.new(lat: 35.68, lon: 139.77, elevation_m: 40, geoid_m: 37)
    position = AdsbFov::WGS84.ecef(35.78, 139.82, 10_000)
    velocity = [120.0, -150.0, 80.0]
    before, after = [-0.05, 0.05].map do |dt|
      observer.direction(AdsbFov::Vector3.add(position, AdsbFov::Vector3.scale(velocity, dt)))
    end
    direction = observer.direction(position, velocity)
    assert_in_delta((after.az_deg - before.az_deg) / 0.1, direction.az_rate, 1e-5)
    assert_in_delta((after.el_deg - before.el_deg) / 0.1, direction.el_rate, 1e-5)
    assert_operator(direction.angular_speed, :>, 0)
  end

  test "the geoid must be given and the place is not shown" do
    assert_raise(ArgumentError) { AdsbFov::Observer.new(lat: 35.68, lon: 139.77, elevation_m: 40) }
    shown = AdsbFov::Observer.new(lat: 35.68, lon: 139.77, elevation_m: 40, geoid_m: 37).inspect
    assert_not_match(/35\.68|139\.77/, shown)
  end
end
