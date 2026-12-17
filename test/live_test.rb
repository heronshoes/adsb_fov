# frozen_string_literal: true

require "test_helper"
require "flat_camera"

class LiveTest < Test::Unit::TestCase
  START = Time.utc(2026, 12, 4, 10)
  OBSERVER = AdsbFov::Observer.new(lat: 35.68, lon: 139.77, elevation_m: 40, geoid_m: 37)
  KNOTS = 466.5 # 240 m/s
  DEG_PER_S = 240 / (111_320 * Math.cos(35.78 * Math::PI / 180))

  # Gives the aircraft, each going east at +lat+ and over the meridian of the
  # observer at +over+ seconds from START, as received until +late+ s ago.
  class FakeApi
    Flight = Data.define(:lat, :over, :source, :geometric)

    attr_reader :asked
    attr_accessor :now, :late, :failing

    def initialize(flights)
      @flights = flights.transform_values { |flight| { source: "adsb_icao", geometric: true, lat: 35.78, **flight } }
                        .transform_values { |flight| Flight.new(**flight) }
      @asked = []
      @late = 5
    end

    def point(*place)
      @asked << place
      JSON.generate("now" => now.to_f * 1000, "ac" => @flights.map { |hex, flight| item(hex, flight) })
    end

    def recent(hex)
      @asked << hex
      raise AdsbFov::Sources::Api::Halted.new("test", now + 13) if failing == hex

      flight = @flights.fetch(hex)
      last = ((now - START - late) / 5).floor * 5
      points = ((last - 455)..last).step(5).map { |s| point_at(flight, s) }
      JSON.generate("icao" => hex, "r" => "JA#{hex}", "timestamp" => START.to_f, "trace" => points)
    end

    private

    def lon(flight, seconds) = 139.77 + (seconds - flight.over) * DEG_PER_S

    def point_at(flight, seconds)
      [seconds, flight.lat, lon(flight, seconds), 32_000, KNOTS, 90.0, 0, 0, nil, flight.source,
       (32_800 if flight.geometric)]
    end

    def item(hex, flight)
      { "hex" => hex, "type" => flight.source, "flight" => "T#{hex}", "alt_baro" => 32_000,
        "alt_geom" => (32_800 if flight.geometric), "gs" => KNOTS, "track" => 90.0, "baro_rate" => 0,
        "lat" => flight.lat, "lon" => lon(flight, now - START - 1), "seen_pos" => 1.0 }
    end
  end

  def live(camera: FlatCamera.new, now: 300, **flights)
    @api = FakeApi.new(flights.transform_keys(&:to_s))
    @api.now = START + now
    AdsbFov::Live.new(observer: OBSERVER, camera:, api: @api, clock: -> { @api.now })
  end

  def range(from, to) = (START + from)..(START + to)
  def hexes(passes) = passes.map { |pass| pass.aircraft.hex }

  test "the aircraft on the image, for one request and one more each" do
    live = live(aaaaaa: { over: 300 }, bbbbbb: { over: 900 }, cccccc: { over: 300, lat: 35.0 })
    pass, *others = live.passes(range(280, 300))
    assert_empty(others)
    assert_equal(%w[Taaaaaa JAaaaaaa], [pass.name, pass.aircraft.registration])
    assert_in_delta(599.5, pass.at(START + 300).pixel[0], 2)
    assert_equal([[35.7, 139.8], "aaaaaa"], [@api.asked[0].first(2), *@api.asked.drop(1)])
    assert_empty(live.unlocated(range(280, 300)))
    assert_equal(2, @api.asked.size)
  end

  test "an aircraft that has left the image since" do
    live = live(now: 360, aaaaaa: { over: 300 })
    assert_empty(live.passes(range(350, 360)))
    assert_equal(%w[aaaaaa], hexes(live.passes(range(290, 300))))
  end

  test "what goes on is asked for again after the interval, what is over is not" do
    live = live(aaaaaa: { over: 300 })
    live.passes(range(280, 300))
    @api.now += 9
    live.passes(range(280, 309))
    assert_equal(2, @api.asked.size)
    @api.now += 11
    live.passes(range(280, 320))
    assert_equal(4, @api.asked.size)
    @api.now += 60
    live.passes(range(280, 300))
    assert_equal(4, @api.asked.size)
  end

  test "goes straight on after the last position, for a while and less surely" do
    live = live(aaaaaa: { over: 300 })
    @api.late = 20
    pass = live.passes(range(280, 310)).first
    # The last one is that of the aircraft around, 1 s ago.
    known, after = pass.positions([START + 290, START + 305])
    assert_equal([false, true], [known.extrapolated?, after.extrapolated?])
    assert_in_delta(6, after.fix_age, 1e-3)
    assert_in_delta(599.5 + 5 * DEG_PER_S * 111_320 * Math.cos(35.78 * Math::PI / 180) / 11_130 * 57.3 * 20,
                    after.pixel[0], 5)
    assert_operator(after.error_deg, :>, known.error_deg * 2)
    assert_nil(pass.at(START + 299 + AdsbFov::Live::REACH + 1))
  end

  test "the altitude of one without it is made from the others around" do
    others = %i[b c d].to_h { |letter| [:"#{letter.to_s * 6}", { over: 900 }] }
    position = live(aaaaaa: { over: 300, geometric: false }, **others).at(START + 290).first
    assert_equal(:estimated, position.altitude_source)
    assert_in_delta(32_800 * 0.3048, position.altitude_m, 1)
    assert_empty(live(aaaaaa: { over: 300, geometric: false }).at(START + 290))
  end

  test "an aircraft whose place is not sure" do
    live = live(aaaaaa: { over: 300, source: "mlat" })
    assert_empty(live.passes(range(280, 300)))
    assert_equal(%w[Taaaaaa], live.unlocated(range(280, 300)).map(&:name))
  end

  test "a halt is raised, and what was got until then is kept" do
    live = live(aaaaaa: { over: 300 }, bbbbbb: { over: 305 })
    @api.failing = "bbbbbb"
    assert_raise(AdsbFov::Sources::Api::Halted) { live.passes(range(280, 300)) }
    @api.failing = nil
    @api.now += 60
    assert_equal(%w[aaaaaa bbbbbb], hexes(live.passes(range(280, 300))).sort)
    assert_equal(%w[aaaaaa bbbbbb bbbbbb], @api.asked.drop(1))
  end

  test "another camera uses what was got" do
    live = live(camera: FlatCamera.new(az: 180.0), aaaaaa: { over: 300 })
    assert_empty(live.passes(range(280, 300)))
    live.camera = FlatCamera.new
    assert_equal(%w[aaaaaa], hexes(live.passes(range(280, 300))))
    assert_equal(2, @api.asked.size)
  end

  test "not too long ago" do
    assert_raise(ArgumentError) { live(now: 600).passes(range(290, 300)) }
  end
end
