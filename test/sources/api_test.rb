# frozen_string_literal: true

require "test_helper"
require "tmpdir"

class ApiTest < Test::Unit::TestCase
  START = Time.utc(2026, 12, 17, 9)
  Api = AdsbFov::Sources::Api

  # Gives the answers one after another, and keeps what was asked.
  class Server
    attr_reader :asked

    def initialize(answers)
      @answers = answers
      @asked = []
    end

    def call(uri, headers)
      @asked << [uri.to_s, headers]
      answer = @answers.shift
      raise answer if answer.is_a?(Exception)

      answer
    end
  end

  def setup
    @now = START
    @dir = Dir.mktmpdir
  end

  def teardown = FileUtils.remove_entry(@dir)

  def api(*answers, key: nil, **)
    @server = Server.new(answers)
    Api.new(key:, dir: @dir, transport: @server.method(:call), clock: -> { @now }, **)
  end

  def ok(body = "{}", **headers) = [200, headers.transform_keys { |name| name.to_s.tr("_", "-") }, body]

  def halted(api = self.api(ok)) = assert_raise(Api::Halted) { api.point(35.7, 139.8, 60) }

  test "what is asked for" do
    api = api(ok("a", x_ratelimit_remaining: "498"), ok(Zlib.gzip("b")), [404, {}, ""], key: "secret")
    assert_equal("a", api.point(35.7, 139.8, 60))
    assert_equal("b", api.recent("850e36"))
    assert_nil(api.recent("850e37"))
    assert_equal(%w[/v2/point/35.7/139.8/60 /1/trace/recent/850e36 /1/trace/recent/850e37],
                 @server.asked.map { |uri, _| uri.delete_prefix("https://api.adsb.lol") })
    assert_equal(%w[secret], @server.asked.map { |_, headers| headers["x-api-key"] }.uniq)
    assert_equal([3, 498], [api.requests, api.remaining])
    assert_not_include(api.inspect, "secret")
  end

  test "without a key none is sent, and no address but of 6 digits" do
    api = api(ok, key: "")
    api.point(35.7, 139.8, 60)
    assert_false(@server.asked[0][1].key?("x-api-key"))
    ["~850e36", "850e36/..", "850e3\n"].each { |hex| assert_raise(ArgumentError) { api.recent(hex) } }
  end

  test "too many requests halt all until the time told" do
    error = halted(api([429, { "retry-after" => "13" }, "rate limit exceeded"]))
    assert_equal(START + 13, error.until)
    @now += 12
    other = api(ok) # as another process
    assert_equal(START + 13, halted(other).until)
    assert_empty(@server.asked)
    @now += 1
    assert_equal("{}", other.point(35.7, 139.8, 60))
  end

  test "a refused key halts until resumed, and is not told" do
    error = halted(api([403, {}, "no"], key: "secret"))
    assert_nil(error.until)
    assert_include(error.message, "expired")
    @now += 86_400
    api = api(ok)
    halted(api)
    api.resume!
    assert_equal("{}", api.point(35.7, 139.8, 60))
    halted(api([401, {}, ""], key: "secret"))
    assert_not_include(File.read(File.join(@dir, "api", "HALT.json")), "secret")
  end

  test "no answer, a fault of the server or a broken one halts for a while" do
    [[503, {}, ""], [302, { "location" => "https://example.com" }, ""],
     [404, {}, ""], ok("\x1F\x8Bbroken".b)].each do |answer|
      error = halted(api(answer))
      assert_equal(@now + Api::PAUSE, error.until)
      assert_not_include(error.message, "35.7")
      @now += Api::PAUSE
    end
  end

  test "without an answer it is asked again" do
    api = api(Net::OpenTimeout.new, ok("a"))
    assert_equal("a", api.point(35.7, 139.8, 60))
    assert_equal(2, api.requests)
    error = halted(api(Net::OpenTimeout.new, SocketError.new("no name"), Errno::ECONNRESET.new, ok))
    assert_equal([START + Api::PAUSE, 3], [error.until, @server.asked.size])
  end

  test "the last requests of the day are left" do
    api = api(ok(x_ratelimit_remaining: "10", x_ratelimit_reset: "3600"), reserve: 10)
    assert_equal("{}", api.point(35.7, 139.8, 60))
    assert_equal(START + 3600, halted(api).until)
  end
end
