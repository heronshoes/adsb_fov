# frozen_string_literal: true

# Compares the passes with the lights found in recorded videos. See the README.
#
#   ruby tools/recorded_lights/check.rb SITE.json LIGHTS.jsonl [DIR]

require "adsb_fov"
require "sat_fov"

# The median, over the points of a light, of how far it is from a Pass:
# across [px] its way on the image (positive to the left, the y axis being
# downward), and along it as the time [s] by which the light is ahead.
module Offset
  PX = 6.0
  SECONDS = 2.0
  # Points of a light that are used at most.
  POINTS = 25

  module_function

  def of(pass, points)
    found = points.filter_map { |time, x, y| at(pass, time, x, y) }
    return if found.size < [points.size / 2.0, 1].max

    found.transpose.map { |values| median(values) }
  end

  def at(pass, time, x, y)
    from, to = pass.positions([time - 0.25, time + 0.25]).map { |position| position&.pixel }
    here = pass.at(time)&.pixel
    return unless [from, to, here].all?

    vx, vy = from.zip(to).map { |one, other| (other - one) * 2 }
    ex = x - here[0]
    ey = y - here[1]
    speed = Math.hypot(vx, vy)
    [(ex * vy - ey * vx) / speed, (ex * vx + ey * vy) / speed**2]
  end

  def near?(offset) = offset[0].abs <= PX && offset[1].abs <= SECONDS
  def median(values) = values.sort[values.size / 2]
end

Light = Data.define(:id, :kind, :camera, :points) do
  def self.load(line)
    id, kind, camera, points = JSON.parse(line).values_at("id", "class", "camera", "points")
    points = points.each_slice((points.size / Offset::POINTS.to_f).ceil).map(&:first)
    new(id:, kind:, camera:, points: points.map { |time, x, y| [Time.iso8601(time), x, y] })
  end

  def shift(seconds) = with(points: points.map { |time, x, y| [time + seconds, x, y] })
  def during?(pass) = pass.start_time < points.last[0] + 3 && pass.end_time > points.first[0] - 3

  # [offset, Pass] of the nearest.
  def nearest(passes)
    passes.select { |pass| during?(pass) }.map { |pass| [Offset.of(pass, points), pass] }.select(&:first)
          .min_by { |offset, _| Math.hypot(offset[0], offset[1] * 10) }
  end
end

def quantiles(values)
  sorted = values.map(&:abs).sort
  [0.5, 0.9, 1].map { |q| sorted[((sorted.size - 1) * q).round].round(2) }.join(" / ")
end

site = JSON.parse(File.read(ARGV.fetch(0)))
observer = AdsbFov::Observer.new(lat: site["lat"], lon: site["lon"], elevation_m: site["elev"], geoid_m: site["geoid"])
lights = File.foreach(ARGV.fetch(1)).map { |line| Light.load(line) }
first, last = lights.flat_map { |light| light.points.map(&:first) }.minmax
range = (first - 900)..(last + 900)
tracks = AdsbFov::TrackStore.new(observer:, dir: ARGV[2]).tracks(range)
found = lights.map(&:camera).uniq.to_h do |path|
  finder = AdsbFov::Finder.new(observer:, camera: SatFov::Camera.load(path), tracks:)
  [path, { passes: finder.passes(range), unlocated: finder.unlocated(range) }]
end

[0, 300, -300, 600].each do |shift|
  puts "", shift.zero? ? "the lights" : "control: the lights #{shift} s later"
  lights.group_by(&:kind).each do |kind, group|
    results = group.map { |light| [light, light.shift(shift).nearest(found[light.camera][:passes])] }
    near = results.select { |_, best| best && Offset.near?(best[0]) }
    puts "  #{kind}: #{near.size} of #{group.size} within #{Offset::PX} px and #{Offset::SECONDS} s"
    next if near.empty? || !shift.zero?

    across, ahead = near.map { |_, best| best[0] }.transpose
    puts "    across #{quantiles(across)} px (median, 90 %, max), signed median #{Offset.median(across).round(2)}"
    puts "    time   #{quantiles(ahead)} s, signed median #{Offset.median(ahead).round(2)}"
  end
end

puts "", "each light"
lights.each do |light|
  offset, pass = light.nearest(found[light.camera][:passes])
  position = pass&.at(light.points[light.points.size / 2][0])
  where = position && format("el %<el>.0f %<km>.0f km %<source>s/%<altitude>s error %<error>.2f deg",
                             el: position.el_deg, km: position.range_km, source: position.source,
                             altitude: position.altitude_source, error: position.error_deg)
  unlocated = found[light.camera][:unlocated].select { |one| light.during?(one) }.map(&:name)
  puts [light.points[0][0].getlocal("+09:00").strftime("%H:%M:%S"), light.kind, "#{light.points.size} points",
        offset ? format("%<px>.1f px %<s>.2f s", px: offset[0], s: offset[1]) : "-",
        offset && Offset.near?(offset) ? "ok" : "NO", pass&.name, pass&.aircraft&.type, where,
        unlocated.empty? ? nil : "unlocated: #{unlocated.join(" ")}"].compact.join("  ")
end
