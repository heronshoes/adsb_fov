# frozen_string_literal: true

require "test_helper"

class TrackTest < Test::Unit::TestCase
  START = 1_800_000_000.0
  SPEED = 230.0 # m/s
  HEIGHT = 10_000.0
  # An orbit of 15 km radius: 230 m/s turns 0.88 deg/s.
  RADIUS = 15_000.0
  RATE = SPEED / RADIUS

  # The place on a turn to the left about (35.68, 139.77), on its tangent plane at
  # first order, and the track there.
  def turning(seconds, **)
    angle = RATE * seconds
    north = 110_940.6 + 2_000 * HEIGHT / 6_371_000 * 55.5
    east = AdsbFov::WGS84::SEMI_MAJOR_M * Math.cos(35.68 * AdsbFov::DEG2RAD) * AdsbFov::DEG2RAD
    AdsbFov::Fix.new(time: START + seconds, lat: 35.68 + RADIUS * Math.sin(angle) / north,
                     lon: 139.77 + RADIUS * Math.cos(angle) / east, altitude_m: HEIGHT, speed: SPEED,
                     track_deg: -angle * AdsbFov::RAD2DEG % 360, vertical_rate: 0.0, **)
  end

  def track(*fixes) = AdsbFov::Track.new(aircraft: AdsbFov::Aircraft.new(hex: "abc123"), fixes:)
  def at(track, seconds) = track.at(Time.at(START + seconds))

  def apart(state, fix) = AdsbFov::Vector3.norm(AdsbFov::Vector3.sub(state.position, fix.ecef_m))

  test "a turn is followed between fixes 20 s apart" do
    state = at(track(turning(0), turning(20)), 10)
    assert_operator(apart(state, turning(10)), :<, 15)
    assert_in_delta(SPEED, state.ground_speed, 2)
    assert_in_delta(HEIGHT, state.altitude_m, 1)
    assert_equal([:adsb, :geometric, 10.0], [state.source, state.altitude_source, state.fix_age])
  end

  test "the fixes themselves are met, the last one too" do
    fixes = [0, 8, 20].map { |seconds| turning(seconds) }
    [0, 8, 20].zip(fixes) { |seconds, fix| assert_in_delta(0, apart(at(track(*fixes), seconds), fix), 1e-3) }
  end

  test "the velocity is made from the positions when it is not reported" do
    bare = (0..8).map { |i| turning(i * 5).with(speed: nil, track_deg: nil, vertical_rate: nil, source: :mlat) }
    state = at(track(*bare), 17.5)
    assert_operator(apart(state, turning(17.5)), :<, 15)
    assert_equal(:mlat, state.source)
  end

  test "no state outside the fixes, over a long gap, on the ground or without an altitude" do
    track = track(turning(0), turning(20), turning(81), turning(90).with(on_ground: true), turning(95),
                  turning(100), turning(105).with(altitude_m: nil))
    assert_not_nil(at(track, 10))
    [-1, 50, 85, 92, 102, 106].each { |seconds| assert_nil(at(track, seconds), "at #{seconds} s") }
    assert_nil(at(track(turning(0)), 0))
    assert_nil(at(track, -1))
  end

  test "there is a state at both ends of each span" do
    track = track(turning(0.1), turning(10.3), turning(100.7), turning(110.9), turning(200))
    assert_equal([[0.1, 10.3], [100.7, 110.9]],
                 track.spans.map { |span| [span.begin, span.end].map { |time| (time - START).round(3) } })
    track.spans.flat_map { |span| [span.begin, span.end] }.each { |time| assert_not_nil(track.at(Time.at(time))) }
    assert_nil(at(track, 10.4))
    assert_nil(at(track, 200))
  end

  test "fixes are put in order and those of the same time left out" do
    track = track(turning(5), turning(0), turning(5).with(lat: 0.0))
    assert_equal([START, START + 5], track.fixes.map(&:time))
    assert_not_equal(0.0, track.fixes.last.lat)
  end

  test "the callsign is the last one reported, or the first one after" do
    track = track(turning(0), turning(5, callsign: "ANA1"), turning(10), turning(15, callsign: "ANA2"), turning(20))
    assert_equal(%w[ANA1 ANA1 ANA2], [2, 12, 18].map { |seconds| at(track, seconds).callsign })
    assert_nil(at(track(turning(0), turning(5)), 2).callsign)
  end

  test "a slice keeps the callsign reported before it" do
    part = track(turning(0, callsign: "ANA1"), turning(5), turning(10), turning(15)).slice(START + 4, START + 10)
    assert_equal([START + 5, START + 10], part.fixes.map(&:time))
    assert_equal("ANA1", at(part, 7).callsign)
    assert_empty(track(turning(0)).slice(START + 1, START + 2).fixes)
  end

  test "with a reach it goes straight on after the last fix" do
    fixes = [turning(0), turning(10)]
    track = AdsbFov::Track.new(aircraft: AdsbFov::Aircraft.new(hex: "abc123"), fixes:, reach: 15.0)
    assert_equal([START..(START + 25)], track.spans)
    state = at(track, 14)
    assert_equal([true, 4.0], [state.extrapolated?, state.fix_age.round(3)])
    assert_in_delta(0.5 * SPEED * RATE * 4**2, apart(state, turning(14)), 2)
    assert_in_delta(0, apart(at(track, 10), turning(10)), 1e-3)
    assert_not_nil(track.at(Time.at(track.spans.last.end)))
    assert_nil(at(track, 26))
    assert_nil(at(track.slice(START, START + 5), 6))
    grounded = AdsbFov::Track.new(aircraft: track.aircraft, fixes: [*fixes, turning(20, on_ground: true)], reach: 15.0)
    assert_nil(at(grounded, 22))
    single = AdsbFov::Track.new(aircraft: track.aircraft, fixes: [turning(0, source: :mlat)], reach: 15.0)
    assert_empty(single.spans)
    assert_nil(at(single, 5))
  end
end
