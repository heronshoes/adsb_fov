# frozen_string_literal: true

require "time"

module AdsbFov
  # The entry point: the aircraft in the field of view of a camera.
  #
  #   range  = Time.utc(2026, 12, 4, 9)..Time.utc(2026, 12, 4, 10)
  #   finder = AdsbFov::Finder.new(observer:, camera:, tracks: store.tracks(range))
  #   finder.passes(range)     # => [Pass, ...]
  #   finder.at(time)          # => [Position, ...]
  #   finder.unlocated(range)  # => [Unlocated, ...]
  #
  # No pass does not mean that a light is not an aircraft: not all of them
  # tell their positions, and not all that do are received.
  class Finder
    # Without a fix of any aircraft for so long, there are no data [s].
    SILENCE = 300.0

    attr_reader :view, :tracks, :max_error_deg

    # camera            :: see View
    # tracks            :: Tracks (TrackStore#tracks)
    # min_elevation_deg :: aircraft lower than this are left out
    # max_range_km      :: and those farther than this (nil: none)
    # max_error_deg     :: where the direction may be farther off than this,
    #                      no position is given (#unlocated)
    def initialize(observer:, camera:, tracks:, min_elevation_deg: 5.0, max_range_km: nil, max_error_deg: 0.5)
      @view = View.new(observer:, camera:)
      @tracks = tracks
      @max_error_deg = max_error_deg
      @search = Search.new(view:, max_error_deg:, min_elevation_deg:, max_range_km:)
    end

    # The passes over the image within +range+ (of Times), in the order of
    # their start.
    def passes(range)
      stretches(range, :located).map do |track, stretch|
        Pass.new(track:, view:, start_time: Time.at(stretch.from).utc, end_time: Time.at(stretch.to).utc,
                 node_range: Time.at(stretch.span.begin).utc..Time.at(stretch.span.end).utc, limit_deg: max_error_deg)
      end
    end

    # The aircraft that seem to be on the image but whose positions are not
    # sure enough (mostly MLAT), in the order of their start.
    def unlocated(range)
      stretches(range, :unlocated).map do |track, stretch|
        Unlocated.new(aircraft: track.aircraft, callsign: track.callsign_at(stretch.from),
                      start_time: Time.at(stretch.from).utc, end_time: Time.at(stretch.to).utc)
      end
    end

    # The Positions on the image at +time+, the nearest aircraft first.
    def at(time)
      tracks.filter_map { |track| view.position(track, time) }
            .select { |position| @search.kind(position) == :located }.sort_by(&:range_km)
    end

    # The parts of +range+ with data: those with a fix of any aircraft,
    # wherever it is, not more than SILENCE apart.
    def coverage(range)
      times = tracks.flat_map { |track| track.fixes.map(&:time) }.grep(range.begin.to_f..range.end.to_f).sort
      times.slice_when { |one, other| other - one > SILENCE }
           .map { |part| Time.at(part.first).utc..Time.at(part.last).utc }
    end

    private

    def stretches(range, kind)
      seconds = range.begin.to_f..range.end.to_f
      tracks.flat_map { |track| @search.stretches(track, seconds).map { |stretch| [track, stretch] } }
            .select { |_, stretch| stretch.kind == kind }.sort_by { |_, stretch| stretch.from }
    end
  end
end
