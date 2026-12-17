# frozen_string_literal: true

require "test_helper"
require "flat_camera"

class FinderTest < Test::Unit::TestCase
  START = Time.utc(2026, 12, 4, 10)
  OBSERVER = AdsbFov::Observer.new(lat: 35.68, lon: 139.77, elevation_m: 40, geoid_m: 37)
  SPEED = 240.0
  M_PER_DEG = 111_320 * Math.cos(35.78 * Math::PI / 180)

  # Going east at 35.78 N (11 km north of the observer), over its meridian at
  # +over+ seconds from START.
  def track(hex, over: 300, count: 61, lat: 35.78, height: 10_000.0, **)
    fixes = Array.new(count) do |i|
      AdsbFov::Fix.new(time: START.to_f + i * 10, lat:, lon: 139.77 + (i * 10 - over) * SPEED / M_PER_DEG,
                       altitude_m: height, speed: SPEED, track_deg: 90.0, vertical_rate: 0.0, callsign: "T#{hex}", **)
    end
    AdsbFov::Track.new(aircraft: AdsbFov::Aircraft.new(hex:, registration: "JA#{hex}"), fixes:)
  end

  def finder(*tracks, camera: FlatCamera.new, **) = AdsbFov::Finder.new(observer: OBSERVER, camera:, tracks:, **)
  def range(from = 0, to = 600) = (START + from)..(START + to)

  test "a pass over the image" do
    pass, *others = finder(track("1")).passes(range)
    assert_empty(others)
    assert_equal(%w[T1 JA1], [pass.name, pass.aircraft.registration])
    middle = pass.at(START + 300)
    assert_in_delta(0, (middle.az_deg + 180) % 360 - 180, 0.1)
    assert_in_delta(599.5, middle.pixel[0], 2)
    assert_in_delta(SPEED / 14_900 * AdsbFov::RAD2DEG, middle.angular_speed, 0.02)
    assert_equal([:adsb, :geometric, 0.0], [middle.source, middle.altitude_source, middle.fix_age])
    # 30 deg to each side of the north: 11.1 km * tan 30 deg
    assert_in_delta(2 * 11_100 * Math.tan(Math::PI / 6) / SPEED, pass.duration, 2)
    assert_in_delta(0, middle.time - pass.start_time - pass.duration / 2, 1)
  end

  test "the ends are where it enters and leaves the image" do
    pass = finder(track("1")).passes(range).first
    [[pass.start_time - 0.05, false], [pass.start_time + 0.05, true],
     [pass.end_time - 0.05, true], [pass.end_time + 0.05, false]].each do |time, on_image|
      assert_equal(on_image, pass.at(time).on_image?)
    end
    assert_nil(pass.at(START - 1)) # outside the track
    assert_equal([nil, true], pass.positions([START - 1, START + 300]).map { |position| position&.on_image? })
  end

  test "only within the range" do
    finder = finder(track("1"))
    cut = finder.passes(range(300, 310)).first
    assert_equal([START + 300, START + 310], [cut.start_time, cut.end_time])
    assert_true(cut.at(START + 320).on_image?)
    assert_empty(finder.passes(range(0, 100)))
  end

  test "a gap in the track makes two passes" do
    whole = track("1")
    fixes = whole.fixes[0..27] + whole.fixes[34..]
    cut = AdsbFov::Track.new(aircraft: whole.aircraft, fixes:)
    passes = finder(cut, camera: FlatCamera.new(image_size: [2800, 800])).passes(range)
    assert_equal([START + 270, START + 340], [passes[0].end_time, passes[1].start_time])
    assert_nil(passes[0].at(START + 341))
  end

  test "the aircraft on the image at a time, the nearest first" do
    finder = finder(track("far", lat: 35.8), track("near"), track("later", over: 500), track("behind", lat: 35.58))
    assert_equal(%w[near far], finder.at(START + 300).map { |position| position.aircraft.hex })
    assert_empty(finder.at(START - 10))
    assert_equal(%w[near far later], finder.passes(range).sort_by(&:start_time).map { |pass| pass.aircraft.hex }
                                           .sort_by { |hex| %w[near far later].index(hex) })
  end

  test "an aircraft whose place is not sure is told without a position" do
    finder = finder(track("mlat", source: :mlat), track("adsb", over: 310))
    assert_equal(%w[adsb], finder.passes(range).map { |pass| pass.aircraft.hex })
    assert_equal(%w[adsb], finder.at(START + 300).map { |position| position.aircraft.hex })
    unlocated = finder.unlocated(range)
    assert_equal(%w[Tmlat], unlocated.map(&:name))
    assert_true((unlocated[0].start_time..unlocated[0].end_time).cover?(START + 300))
    assert_false(unlocated[0].respond_to?(:at))
    all = finder(track("mlat", source: :mlat), max_error_deg: 5.0)
    assert_equal([1, 0], [all.passes(range).size, all.unlocated(range).size])
  end

  test "the limits of the elevation and the distance" do
    assert_empty(finder(track("1"), min_elevation_deg: 45).passes(range))
    assert_empty(finder(track("1"), max_range_km: 10).passes(range))
    assert_equal(1, finder(track("1"), max_range_km: 20).passes(range).size)
  end

  test "no pass is missed by the long steps away from the image" do
    random = Random.new(2)
    camera = FlatCamera.new(az: 40.0, el: 45.0, image_size: [400, 300])
    tracks = Array.new(60) do |i|
      track(i.to_s, over: random.rand(0.0..600.0), lat: 35.68 + random.rand(0.02..0.15),
                    height: random.rand(500.0..12_000))
    end
    finder = finder(*tracks, camera:, max_error_deg: 90)
    seen = tracks.select { |one| (0..600).step(2).any? { |s| finder.view.position(one, START + s)&.on_image? } }
    assert_operator(seen.size, :>, 5)
    assert_empty(seen.map { |one| one.aircraft.hex } - finder.passes(range).map { |pass| pass.aircraft.hex })
  end

  test "where there are data" do
    late = AdsbFov::Track.new(aircraft: AdsbFov::Aircraft.new(hex: "2"),
                              fixes: track("2").fixes.map { |fix| fix.with(time: fix.time + 1000) })
    assert_equal([START..(START + 600), (START + 1000)..(START + 1500)],
                 finder(track("1"), late).coverage(range(0, 1500)))
    assert_empty(finder.coverage(range))
  end

  test "a camera without its center in the lens model" do
    blind = Object.new
    def blind.image_size = [10, 10]
    def blind.pixel_to_sky(_, _) = nil
    assert_raise(ArgumentError) { finder(camera: blind) }
  end
end
