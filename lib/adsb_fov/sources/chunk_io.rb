# frozen_string_literal: true

module AdsbFov
  module Sources
    # Reads an Enumerator of Strings as an IO that only goes forward, with
    # what Gem::Package::TarReader needs.
    class ChunkIO
      attr_reader :pos

      def initialize(chunks)
        @chunks = chunks
        @chunk = "".b
        @offset = 0 # of the next byte in the chunk
        @pos = 0
      end

      # The next +length+ bytes, fewer at the end, nil after it.
      def read(length)
        bytes = "".b
        while bytes.bytesize < length && !eof?
          piece = @chunk.byteslice(@offset, length - bytes.bytesize)
          @offset += piece.bytesize
          bytes << piece
        end
        @pos += bytes.bytesize
        bytes unless bytes.empty? && length.positive?
      end

      def eof?
        while @offset >= @chunk.bytesize
          @chunk = @chunks.next
          @offset = 0
        end
        false
      rescue StopIteration
        true
      end
    end
  end
end
