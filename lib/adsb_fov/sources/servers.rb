# frozen_string_literal: true

require "socket"

module AdsbFov
  module Sources
    # The servers of a host of several addresses, one of which may not answer
    # while the others do: one that failed is not tried again before all the
    # others have failed too. (Net::HTTP goes to the next address only if it
    # cannot connect, not if nothing comes after that.)
    class Servers
      # resolve :: called with the host, gives its addresses
      def initialize(resolve: ->(host) { Addrinfo.getaddrinfo(host, nil, nil, :STREAM).map(&:ip_address).uniq })
        @resolve = resolve
        @failed = []
      end

      # Yields the address to try, and gives what the block does.
      def with(host)
        addresses = @resolve.call(host)
        @failed.clear if (addresses - @failed).empty?
        address = (addresses - @failed).first
        yield address
      rescue *HTTP::NETWORK_ERRORS
        @failed << address if address
        raise
      end
    end
  end
end
