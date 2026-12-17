# frozen_string_literal: true

module AdsbFov
  # One pass of an aircraft over the image. The names are those of
  # SatFov::Pass.
  #
  #   pass.at(time)          # => Position, or nil
  #   pass.positions(times)  # => [Position or nil, ...]
  class Pass
    # When it enters and leaves the image (or the range looked at), as Times.
    attr_reader :start_time, :end_time

    # node_range :: the Times around them in which the aircraft is followed
    # limit_deg  :: of the error of a position (Uncertainty)
    attr_reader :node_range, :limit_deg

    def initialize(track:, view:, start_time:, end_time:, node_range:, limit_deg:)
      @track = track
      @view = view
      @start_time = start_time
      @end_time = end_time
      @node_range = node_range
      @limit_deg = limit_deg
      freeze
    end

    def aircraft = @track.aircraft
    def callsign = @track.callsign_at((start_time + duration / 2).to_f)

    # The callsign, or the registration or the address without it.
    def name = callsign || aircraft.registration || aircraft.hex
    def duration = end_time - start_time
    def cover?(time) = time.between?(start_time, end_time)

    # The Position at +time+, before and after the pass too (without a pixel
    # off the image). nil outside node_range, and where its error may be more
    # than the limit.
    def at(time)
      return unless node_range.cover?(time)

      position = @view.position(@track, time)
      position if position && position.error_deg <= limit_deg
    end

    def positions(times) = times.map { |time| at(time) }

    def to_h = { name:, callsign:, aircraft: aircraft.to_h, start_time:, end_time: }

    def inspect = "#<#{self.class} #{name} #{start_time.iso8601}..#{end_time.iso8601}>"
  end

  # An aircraft that seems to be on the image from +start_time+ to
  # +end_time+, but whose position is not sure enough to tell where.
  Unlocated = Data.define(:aircraft, :callsign, :start_time, :end_time) do
    def name = callsign || aircraft.registration || aircraft.hex
  end
end
