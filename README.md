# AdsbFov

AdsbFov tells which aircraft appear in the field of view (FOV) of a fixed camera: where
they are on the image (pixels) and what they are (callsign, registration, type), from the
open flight data (ADS-B) of [adsb.lol](https://www.adsb.lol/).

The matching of the aircraft with detected trails of light belongs to the software that uses
AdsbFov.

This gem is under development. Past nights work; the live data do not yet.

## Installation

The gem is not published to RubyGems.org. Add it to the Gemfile from a copy of this
repository:

```ruby
gem "adsb_fov", path: "../adsb_fov"
```

Ruby 3.2 or later.

## Usage

```ruby
require "adsb_fov"

# elevation_m: above the sea; geoid_m: of the geoid above the ellipsoid there
observer = AdsbFov::Observer.new(lat: 35.68, lon: 139.77, elevation_m: 40, geoid_m: 37)
range    = Time.utc(2026, 12, 4, 9)..Time.utc(2026, 12, 4, 10)

store = AdsbFov::TrackStore.new(observer:)
store.days_of(range).each { |day| store.fetch(day) }  # once a day of data: 3.4 GB pass by

finder = AdsbFov::Finder.new(observer:, camera:, tracks: store.tracks(range))
passes = finder.passes(range)         # => [AdsbFov::Pass, ...] over the image

pass = passes.first
pass.callsign                         # => "ANA891"
pass.aircraft.registration            # => "JA887A"
pass.aircraft.type                    # => "B789"
pass.start_time; pass.end_time        # when it enters and leaves the image

pos = pass.at(pass.start_time + 3.2)  # any time within the pass, or around it
pos.pixel                             # => [x, y], or nil off the image
pos.az_deg; pos.el_deg; pos.range_km; pos.angular_speed

finder.at(Time.utc(2026, 12, 4, 9, 24, 28))  # => [AdsbFov::Position, ...] on the image then
finder.unlocated(range)               # aircraft on the image, but not sure where
finder.coverage(range)                # the parts of the range with data
```

The archive of a day (of UTC) is out about 03:30 UTC the day after. The traces within
150 km are kept in `$XDG_CACHE_HOME/adsb_fov` (or `~/.cache/adsb_fov`), about 20 MB a day.

The camera is any object with these methods, e.g. a `SatFov::Camera`:

```ruby
camera.sky_to_pixel(az, el)   # => [x, y], or nil off the image
camera.pixel_to_sky(x, y)     # => [az, el]
camera.image_size             # => [width, height]
```

Directions are the azimuth (north 0°, east 90°) and the apparent elevation, in degrees.

Where the direction of an aircraft may be farther off than `max_error_deg:` (0.5°), no
position is given. This leaves out most aircraft that do not tell their positions but are
located by the receivers (MLAT), unless they are far. No pass does not mean that a light is
not an aircraft: not all of them are in the data.

## Development

After checking out the repo, run `bin/setup` to install dependencies. Then, run `rake` to
run the tests and RuboCop. You can also run `bin/console` for an interactive prompt.

## License

The gem is available as open source under the terms of the
[MIT License](https://opensource.org/licenses/MIT).

### Data

The gem contains no flight data. The data of adsb.lol that it downloads are made available
under the [Open Database License (ODbL) 1.0](https://opendatacommons.org/licenses/odbl/1-0/),
not the MIT License. If you publish images, videos or pages made with them, include a notice
such as:

> Contains information from [adsb.lol](https://www.adsb.lol/), which is made available here
> under the [Open Database License (ODbL)](https://opendatacommons.org/licenses/odbl/1-0/).

If you publish the data themselves, or a database derived from them, the ODbL applies to it.

## Code of Conduct

Everyone interacting in the AdsbFov project's codebases is expected to follow the
[code of conduct](CODE_OF_CONDUCT.md).
