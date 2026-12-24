# frozen_string_literal: true

require "fileutils"
require "time"

module AdsbFov
  module Sources
    # Counts the requests of the day (of UTC, as the server does) in a file,
    # for all the processes together.
    class DayCount
      def initialize(path, per_day:, clock:)
        @path = path
        @per_day = per_day
        @clock = clock
      end

      # Adds one.
      def add
        FileUtils.mkdir_p(File.dirname(@path))
        File.open(@path, File::RDWR | File::CREAT) do |file|
          file.flock(File::LOCK_EX)
          count = made(file.read) + 1
          file.rewind
          file.write("#{today} #{count}\n")
          file.truncate(file.pos)
        end
      end

      # Those left of today.
      def left
        text = File.open(@path) do |file|
          file.flock(File::LOCK_SH)
          file.read
        end
        [@per_day - made(text), 0].max
      rescue Errno::ENOENT
        @per_day
      end

      # Until the count begins again [s].
      def seconds_left = 86_400 - (@clock.call.to_i % 86_400)

      private

      def today = @clock.call.getutc.strftime("%F")

      # Those made today; none if the text is of another day, or broken.
      def made(text) = text[/\A#{today} (\d+)$/, 1].to_i
    end
  end
end
