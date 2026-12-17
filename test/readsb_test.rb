# frozen_string_literal: true

require "test_helper"

class ReadsbTest < Test::Unit::TestCase
  # Made up, in the format of readsb.
  DOCUMENT = {
    "icao" => "abc123", "r" => "JA000X", "t" => "B789", "desc" => "BOEING 787-9", "dbFlags" => 9,
    "timestamp" => 1_800_000_000.5,
    "trace" => [
      [0, 35.0, 139.0, 10_000, 400.0, 90.0, 0, 600, { "flight" => "TST123  " }, "adsb_icao", 10_500, 660, 300, 0.5],
      [5.25, 35.0, 139.01, 10_050, 400.0, 90.0, 1, 600, nil, "mlat", nil, nil, nil, nil],
      [9, 35.0, 139.02, 10_600, nil, nil, 8, nil, { "flight" => "        " }, "adsb_icao", nil, nil, nil, nil],
      [12, 35.0, 139.02, "ground", 5.0, 90.0, 0, nil],
      [12, 35.0, 139.02, nil, 5.0, 90.0, 0, nil, nil, "tisb_icao", nil, nil, nil, nil]
    ]
  }.freeze

  def fixes = AdsbFov::Readsb.trace(DOCUMENT).fixes

  test "the aircraft" do
    aircraft = AdsbFov::Readsb.trace(JSON.generate(DOCUMENT)).aircraft
    assert_equal(["abc123", "JA000X", "B789", "BOEING 787-9", nil, %i[military ladd]], aircraft.to_h.values)
    assert_nil(AdsbFov::Readsb.trace(DOCUMENT.slice("icao", "timestamp", "trace")).aircraft.registration)
  end

  test "a point in SI units" do
    fix = fixes.first
    assert_equal([1_800_000_000.5, 35.0, 139.0], [fix.time, fix.lat, fix.lon])
    assert_equal([:adsb, "TST123"], [fix.source, fix.callsign])
    assert_in_delta(3200.4, fix.altitude_m, 1e-6)
    assert_in_delta(3048, fix.pressure_altitude_m, 1e-6)
    assert_in_delta(205.7778, fix.speed, 1e-4)
    assert_in_delta(3.3528, fix.vertical_rate, 1e-6) # the geometric rate rather than the other
  end

  test "points with less" do
    mlat, geometric, ground = fixes.drop(1)
    assert_equal([:mlat, nil, nil, nil], [mlat.source, mlat.altitude_m, mlat.altitude_source, mlat.callsign])
    assert_in_delta(3.048, mlat.vertical_rate, 1e-6)
    assert_equal([:geometric, nil, nil, nil],
                 [geometric.altitude_source, geometric.pressure_altitude_m, geometric.speed, geometric.callsign])
    assert_equal([true, nil, :unknown], [ground.on_ground?, ground.altitude_m, ground.source])
    assert_equal(4, fixes.size) # one of the same time left out
  end

  test "what is not a trace" do
    ["", "[]", "{", { "icao" => "abc123" }, DOCUMENT.merge("trace" => [[0, nil, 139.0]]), DOCUMENT.merge("trace" => 1),
     DOCUMENT.merge("trace" => [nil])].each do |document|
      assert_raise(AdsbFov::Readsb::FormatError) { AdsbFov::Readsb.trace(document) }
    end
  end

  # Made up too, as of /v2.
  ANSWER = {
    "now" => 1_800_000_000_500,
    "ac" => [
      { "hex" => "abc123", "type" => "adsb_icao", "flight" => "TST123  ", "r" => "JA000X", "t" => "B789",
        "dbFlags" => 1, "alt_baro" => 10_000, "alt_geom" => 10_500, "gs" => 400.0, "track" => 90.0,
        "baro_rate" => 600, "geom_rate" => 660, "lat" => 35.0, "lon" => 139.0, "seen_pos" => 2.5 },
      { "hex" => "abc124", "type" => "mlat", "alt_baro" => "ground", "lat" => 35, "lon" => 139, "seen_pos" => 0 },
      { "hex" => "abc125", "type" => "mode_s", "alt_baro" => 10_000 }
    ]
  }.freeze

  test "the aircraft around" do
    one, ground, *others = AdsbFov::Readsb.snapshot(JSON.generate(ANSWER))
    assert_empty(others) # one has no place
    assert_equal(["abc123", "JA000X", [:military]], one.aircraft.to_h.values_at(:hex, :registration, :flags))
    fix = one.fixes.first
    assert_equal([1_799_999_998.0, :adsb, "TST123"], [fix.time, fix.source, fix.callsign])
    assert_in_delta(152.4, fix.altitude_difference, 1e-6)
    assert_in_delta(3.3528, fix.vertical_rate, 1e-6)
    assert_equal([true, nil, :mlat], [ground.fixes[0].on_ground?, ground.fixes[0].pressure_altitude_m,
                                      ground.fixes[0].source])
  end

  test "what is not an answer of /v2" do
    ["", "[]", "{}", ANSWER.merge("ac" => nil), ANSWER.merge("ac" => [{ "lat" => 1, "lon" => 2 }]),
     ANSWER.merge("ac" => [ANSWER["ac"][0].merge("alt_geom" => "high")])].each do |document|
      assert_raise(AdsbFov::Readsb::FormatError) { AdsbFov::Readsb.snapshot(document) }
    end
  end
end
