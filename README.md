# AdsbFov

AdsbFov tells which aircraft appear in the field of view (FOV) of a fixed camera: where
they are on the image (pixels) and what they are (callsign, registration, type), from the
open flight data (ADS-B) of [adsb.lol](https://www.adsb.lol/).

The matching of the aircraft with detected trails of light belongs to the software that uses
AdsbFov.

This gem is under development: nothing but the skeleton is here yet.

## Installation

The gem is not published to RubyGems.org. Add it to the Gemfile from a copy of this
repository:

```ruby
gem "adsb_fov", path: "../adsb_fov"
```

Ruby 3.2 or later.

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
