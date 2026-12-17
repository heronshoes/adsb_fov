# frozen_string_literal: true

require "test_helper"
require "socket"

# Against a server on this machine.
class HTTPTest < Test::Unit::TestCase
  BODY = "0123456789"

  def with_server
    server = TCPServer.new("127.0.0.1", 0)
    thread = Thread.new { loop { serve(server.accept) } }
    yield "http://127.0.0.1:#{server.addr[1]}"
  ensure
    thread&.kill
    server&.close
  end

  def serve(socket)
    request = []
    while (line = socket.gets&.chomp) && !line.empty?
      request << line
    end
    socket.write(answer(request))
  ensure
    socket.close
  end

  def answer(request)
    from = request.join("\n")[/^Range: bytes=(\d+)-/i, 1]
    case request.first
    when %r{/moved} then "HTTP/1.1 302 Found\r\nLocation: /body\r\nContent-Length: 0\r\n\r\n"
    when %r{/loop} then "HTTP/1.1 302 Found\r\nLocation: /loop\r\nContent-Length: 0\r\n\r\n"
    when %r{/cut} then "HTTP/1.1 200 OK\r\nContent-Length: 100\r\n\r\n#{BODY}"
    when %r{/body} then with_body("HTTP/1.1 #{from ? "206 Partial Content" : "200 OK"}", BODY[from.to_i..])
    else "HTTP/1.1 404 Not Found\r\nContent-Length: 0\r\n\r\n"
    end
  end

  def with_body(status, text) = "#{status}\r\nContent-Length: #{text.size}\r\n\r\n#{text}"

  def get(url, **)
    body = +""
    AdsbFov::Sources::HTTP.new.get(url, **) { |chunk| body << chunk }
    body
  end

  test "follows redirects, and begins where it is told" do
    with_server do |url|
      assert_equal(BODY, get("#{url}/moved"))
      assert_equal("6789", get("#{url}/moved", from: 6))
    end
  end

  test "raises what can be told apart" do
    with_server do |url|
      error = assert_raise(AdsbFov::Sources::HTTP::StatusError) { get("#{url}/none") }
      assert_equal([404, false], [error.status, error.temporary?])
      assert_raise(AdsbFov::Error) { get("#{url}/loop") }
      assert_raise(EOFError) { get("#{url}/cut") }
    end
  end
end
