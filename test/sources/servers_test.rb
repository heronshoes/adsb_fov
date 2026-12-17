# frozen_string_literal: true

require "test_helper"

class ServersTest < Test::Unit::TestCase
  def try(servers, *failing)
    servers.with("host") do |address|
      raise Net::OpenTimeout if failing.include?(address)

      address
    end
  rescue Net::OpenTimeout
    :none
  end

  test "one that failed is left out until all have failed" do
    servers = AdsbFov::Sources::Servers.new(resolve: ->(_) { %w[a b] })
    assert_equal([:none, "b", "b"], Array.new(3) { try(servers, "a") })
    assert_equal([:none, "a"], Array.new(2) { try(servers, "b") })
  end

  test "a host without an address" do
    servers = AdsbFov::Sources::Servers.new(resolve: ->(_) { raise SocketError })
    assert_raise(SocketError) { servers.with("host") { flunk } }
  end
end
