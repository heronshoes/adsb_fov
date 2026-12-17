# frozen_string_literal: true

require "test_helper"
require "date"
require "digest"
require "json"
require "rubygems/package"
require "stringio"
require "zlib"

class ArchiveTest < Test::Unit::TestCase
  DATE = Date.new(2026, 12, 4)
  TRACES = %w[one two three].freeze

  # Serves releases and parts from memory; +cuts+ are the bytes after which
  # the connection of a part fails, once each.
  class FakeHTTP
    attr_reader :requests

    def initialize(bodies, cuts: [], failure: EOFError)
      @bodies = bodies
      @cuts = cuts
      @failure = failure
      @requests = []
    end

    def get(url, from: 0)
      @requests << [url, from]
      body = @bodies[url] or raise AdsbFov::Sources::HTTP::StatusError.new(404, "test")
      cut = @cuts.shift unless url.include?("api.")
      yield body.byteslice(from, cut || body.bytesize)
      raise @failure, "cut" if cut
    end
  end

  def tar
    io = StringIO.new("".b)
    Gem::Package::TarWriter.new(io) do |writer|
      writer.mkdir("./traces", 0o755)
      writer.add_file("./heatmap/00.bin.ttf", 0o644) { |file| file.write("\0" * 3000) }
      TRACES.each_with_index do |text, i|
        body = i.zero? ? text : Zlib.gzip(text) # plain or not
        writer.add_file("./traces/0#{i}/trace_full_abc12#{i}.json", 0o644) { |file| file.write(body) }
      end
    end
    io.string
  end

  def api(server)
    "https://api.github.com/repos/adsblol/globe_history_2026/releases/tags/v2026.12.04-planes-readsb-#{server}-0"
  end

  def release(server, parts, size: nil)
    assets = parts.map do |name, body|
      { name:, size: size || body.bytesize, digest: "sha256:#{Digest::SHA256.hexdigest(body)}",
        browser_download_url: "https://test/#{name}" }
    end
    { api(server) => JSON.generate(tag_name: "v-#{server}", assets: assets.reverse) }
      .merge(parts.to_h { |name, body| ["https://test/#{name}", body] })
  end

  def halves(body = tar) = { "p.tar.aa" => body.byteslice(0, 4000), "p.tar.ab" => body.byteslice(4000..) }

  def traces(http)
    found = []
    AdsbFov::Sources::Archive.new(http:, wait: 0).each_trace(DATE) { |text| found << text }
    found
  end

  test "reads the traces through the parts in order" do
    assert_equal(TRACES, traces(FakeHTTP.new(release("prod", halves))))
  end

  test "goes on from where the download was cut" do
    http = FakeHTTP.new(release("prod", halves), cuts: [1000, 100, 0, 0, 0, 0, 50])
    assert_equal(TRACES, traces(http))
    assert_includes(http.requests, ["https://test/p.tar.aa", 1100])
  end

  test "gives up without progress, and at once when refused" do
    assert_raise(EOFError) { traces(FakeHTTP.new(release("prod", halves), cuts: [10] + [0] * 6)) }
    http = FakeHTTP.new(release("prod", halves).except("https://test/p.tar.aa"))
    assert_raise(AdsbFov::Sources::HTTP::StatusError) { traces(http) }
    assert_equal(1, http.requests.count { |url, _| url.end_with?("aa") })
  end

  test "tells what is not as published" do
    bodies = release("prod", halves)
    spoiled = bodies["https://test/p.tar.ab"].dup.tap { |body| body.setbyte(-1, 1) }
    [spoiled, ""].each do |body|
      http = FakeHTTP.new(bodies.merge("https://test/p.tar.ab" => body))
      assert_raise(AdsbFov::Sources::Download::Corrupt) { traces(http) }
    end
  end

  test "takes the staging server when the other is missing or much smaller" do
    archive = ->(bodies) { AdsbFov::Sources::Archive.new(http: FakeHTTP.new(bodies)).release(DATE).name }
    small = { "s.tar" => "x" }
    assert_equal("v-staging", archive[release("staging", halves)])
    assert_equal("v-staging", archive[release("prod", small).merge(release("staging", halves))])
    assert_equal("v-prod", archive[release("prod", halves).merge(release("staging", halves))])
    assert_raise(AdsbFov::Sources::Archive::NotFound) { archive[{}] }
  end
end
