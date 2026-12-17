# frozen_string_literal: true

require "digest"

module AdsbFov
  module Sources
    # A file to download of a known size (and SHA-256, if not nil), given in
    # pieces as it comes. An interrupted download goes on from where it was.
    class Download
      # What came is not what was published.
      class Corrupt < Error; end

      # Trials in a row without a byte before giving up.
      TRIALS = 6

      attr_reader :url, :size, :sha256

      def initialize(url:, size:, sha256: nil)
        @url = url
        @size = size
        @sha256 = sha256
        freeze
      end

      # Yields the pieces. +wait+ is the seconds before the second trial, as
      # much more before each one after.
      def each_chunk(http, wait: 5)
        digest = Digest::SHA256.new
        done = 0
        failures = 0
        while done < size
          before = done
          error = try(http, done) do |chunk|
            done += chunk.bytesize
            digest << chunk
            yield chunk
          end
          failures = done > before ? 1 : failures + 1
          pause(error, failures, wait) if done < size
        end
        check(done, digest.hexdigest)
      end

      private

      def name = File.basename(url)

      # The failure of the network, if any. Others are raised.
      def try(http, from, &)
        http.get(url, from:, &)
        nil
      rescue HTTP::StatusError => e
        e.temporary? ? e : raise
      rescue *HTTP::NETWORK_ERRORS => e
        e
      end

      def pause(error, failures, wait)
        raise error || Corrupt.new("#{name} ends before its #{size} bytes") if failures >= TRIALS

        sleep(wait * failures)
      end

      def check(done, digest)
        return if done == size && (sha256.nil? || digest == sha256)

        raise Corrupt, "#{name} is not as published (#{done} of #{size} bytes)"
      end
    end
  end
end
