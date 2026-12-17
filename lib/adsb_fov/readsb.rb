# frozen_string_literal: true

require "json"

module AdsbFov
  # Reads the JSON of readsb, the decoder behind adsb.lol and many receivers.
  # Written after the description of the format:
  # https://github.com/wiedehopf/readsb/blob/dev/README-json.md#trace-jsons
  module Readsb
    # Raised for a document that is not of the format.
    class FormatError < Error; end

    FOOT = 0.3048 # m
    KNOT = 1852.0 / 3600 # m/s
    FOOT_PER_MINUTE = FOOT / 60 # m/s

    GEOMETRIC_ALTITUDE = 8 # of the flags of a point
    AIRCRAFT_FLAGS = { 1 => :military, 2 => :interesting, 4 => :pia, 8 => :ladd }.freeze

    module_function

    # The Track of a trace (a JSON text, or the Hash of it).
    def trace(document)
      document = JSON.parse(document) if document.is_a?(String)
      raise FormatError, "not a trace of readsb" unless document.is_a?(Hash)

      start = Float(document.fetch("timestamp"))
      Track.new(aircraft: aircraft(document), fixes: document.fetch("trace").map { |point| fix(point, start) })
    rescue JSON::ParserError, KeyError, TypeError, ArgumentError, NoMethodError => e
      raise FormatError, "invalid trace: #{e.message[0, 200]}"
    end

    def aircraft(document, hex = document.fetch("icao"))
      flags = document["dbFlags"].to_i
      Aircraft.new(hex:, registration: document["r"], type: document["t"],
                   description: document["desc"], operator: document["ownOp"],
                   flags: AIRCRAFT_FLAGS.filter_map { |bit, name| name if flags.anybits?(bit) })
    end

    # The aircraft of an answer of /v2 (a JSON text, or the Hash of it), each
    # a Track of the one Fix last reported. Those without a place are left out.
    def snapshot(document)
      document = JSON.parse(document) if document.is_a?(String)
      raise FormatError, "not an answer of /v2" unless document.is_a?(Hash)

      now = Float(document.fetch("now")) / 1000
      document.fetch("ac").select { |item| item["lat"] && item["lon"] }.map do |item|
        Track.new(aircraft: aircraft(item, item.fetch("hex")), fixes: [last_fix(item, now)])
      end
    rescue JSON::ParserError, KeyError, TypeError, ArgumentError, NoMethodError => e
      raise FormatError, "invalid answer of /v2: #{e.message[0, 200]}"
    end

    # The Fix of an aircraft of /v2 at +now+ (Unix time).
    def last_fix(item, now)
      ground = item["alt_baro"] == "ground"
      Fix.new(time: now - Float(item.fetch("seen_pos")), lat: Float(item["lat"]), lon: Float(item["lon"]),
              altitude_m: scaled(item["alt_geom"], FOOT),
              pressure_altitude_m: ground ? nil : scaled(item["alt_baro"], FOOT),
              speed: scaled(item["gs"], KNOT), track_deg: item["track"],
              vertical_rate: scaled(item["geom_rate"] || item["baro_rate"], FOOT_PER_MINUTE),
              source: source_of(item["type"]), callsign: callsign(item), on_ground: ground)
    end

    # The Fix of a point of a trace that began at +start+ (Unix time).
    def fix(point, start)
      offset, lat, lon, altitude, speed, track_deg, _, _, details, source = point
      Fix.new(time: start + offset, lat: Float(lat), lon: Float(lon), **altitudes(point),
              speed: scaled(speed, KNOT), track_deg:, vertical_rate: scaled(point[11] || point[7], FOOT_PER_MINUTE),
              source: source_of(source), callsign: callsign(details), on_ground: altitude == "ground")
    end

    def altitudes(point)
      altitude = point[3] if point[3].is_a?(Numeric)
      return { altitude_m: scaled(altitude, FOOT) } if altitude && point[6].anybits?(GEOMETRIC_ALTITUDE)

      { altitude_m: scaled(point[10], FOOT), pressure_altitude_m: scaled(altitude, FOOT) }
    end

    # "adsb_icao" and the like are :adsb, "mlat" :mlat, and the others
    # (e.g. "tisb_icao", "adsr_icao") :tisb, :adsr and so on.
    def source_of(text) = text ? text[/\A[^_]+/].to_sym : :unknown

    def callsign(details)
      text = details&.fetch("flight", nil)&.strip
      text unless text.nil? || text.empty?
    end

    def scaled(value, unit) = value && Float(value) * unit

    private_class_method :aircraft, :fix, :last_fix, :altitudes, :source_of, :callsign, :scaled
  end
end
