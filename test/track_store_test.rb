# frozen_string_literal: true

require "test_helper"
require "tmpdir"

class TrackStoreTest < Test::Unit::TestCase
  DAY = Date.new(2026, 12, 4)
  MIDNIGHT = Time.utc(2026, 12, 5)
  OBSERVER = AdsbFov::Observer.new(lat: 35.68, lon: 139.77, elevation_m: 40, geoid_m: 37)

  class FakeArchive
    attr_reader :reads

    def initialize(days)
      @days = days
      @reads = 0
    end

    def release(date)
      raise AdsbFov::Sources::Archive::NotFound, date.to_s unless @days.key?(date)

      AdsbFov::Sources::Archive::Release.new(name: "v-test", parts: [])
    end

    def each_trace(date, release:) # rubocop:disable Lint/UnusedMethodArgument
      @reads += 1
      @days[date].each { |trace| trace.is_a?(Exception) ? raise(trace) : yield(trace) }
    end
  end

  # A trace of points every 10 s from +from+, going north at +lat+.
  def trace(hex, from, count, lat: 35.5, callsign: "TST1")
    points = Array.new(count) do |i|
      details = { "flight" => callsign } if i.zero?
      [i * 10, lat + i * 0.02, 139.8, 30_000, 432, 0, 0, 0, details, "adsb_icao", 30_500]
    end
    JSON.generate("icao" => hex, "timestamp" => from.to_f, "trace" => points)
  end

  def days
    { DAY => [trace("aaaaaa", MIDNIGHT - 50, 5), trace("ffffff", MIDNIGHT - 50, 5, lat: 50.0)],
      DAY + 1 => [trace("aaaaaa", MIDNIGHT, 5, lat: 35.6, callsign: "TST2"), trace("bbbbbb", MIDNIGHT + 3600, 5)] }
  end

  def with_store(days = self.days)
    Dir.mktmpdir do |dir|
      archive = FakeArchive.new(days)
      yield AdsbFov::TrackStore.new(observer: OBSERVER, dir:, archive:), archive
    end
  end

  def files(store) = Dir.glob("**/*", base: store.dir).select { |path| File.file?(File.join(store.dir, path)) }

  test "keeps the traces near the observer, and downloads a day once" do
    with_store do |store, archive|
      2.times { store.fetch(DAY) }
      assert_equal(1, archive.reads)
      assert_equal(["archive/N35.7_E139.8_150km/2026-12-04.jsonl.gz"], files(store))
      assert_equal(%w[aaaaaa], store.tracks((MIDNIGHT - 60)..(MIDNIGHT - 1)).map { |track| track.aircraft.hex })
    end
  end

  test "an aircraft goes on over midnight" do
    with_store do |store|
      [DAY, DAY + 1].each { |day| store.fetch(day) }
      track, *others = store.tracks((MIDNIGHT - 30)..(MIDNIGHT + 30))
      assert_empty(others) # the other one comes an hour later
      assert_equal(10, track.fixes.size)
      assert_equal(%w[TST1 TST2], [-5, 5].map { |seconds| track.at(MIDNIGHT + seconds).callsign })
    end
  end

  test "a day not fetched is told, not taken for an empty sky" do
    with_store do |store|
      store.fetch(DAY)
      assert_raise(AdsbFov::TrackStore::Missing) { store.tracks((MIDNIGHT - 30)..(MIDNIGHT + 30)) }
      assert_raise(AdsbFov::Sources::Archive::NotFound) { store.fetch(DAY + 7) }
    end
  end

  test "nothing is left of a download that fails" do
    with_store({ DAY => days[DAY] + [AdsbFov::Sources::Download::Corrupt.new("cut")] }) do |store|
      assert_raise(AdsbFov::Sources::Download::Corrupt) { store.fetch(DAY) }
      assert_empty(files(store))
      assert_false(store.fetched?(DAY))
    end
  end

  test "a few bad traces are passed over, many are another format" do
    bad = '{"icao":"cccccc","trace":[[0,35.5,139.8,'
    with_store({ DAY => [bad] + [trace("aaaaaa", MIDNIGHT - 50, 5)] * 100 }) do |store|
      store.fetch(DAY)
      assert_equal(1, store.tracks((MIDNIGHT - 60)..(MIDNIGHT - 1)).size)
    end
    with_store({ DAY => [bad, trace("aaaaaa", MIDNIGHT - 50, 5)] }) do |store|
      assert_raise(AdsbFov::Error) { store.fetch(DAY) }
    end
    with_store({ DAY => [] }) { |store| assert_raise(AdsbFov::Error) { store.fetch(DAY) } }
  end
end
