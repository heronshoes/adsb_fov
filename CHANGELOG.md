## [Unreleased]

## [0.1.2] - 2026-12-26

- With a key, `Sources::Api` counts the requests of the day itself, as the server does not tell how many are left: `#remaining` gives them, and the last ones (`reserve`) are left too. `per_day:` is for a key of more than 500 a day.
- `Live` gives the passes of the last minutes from the live API of adsb.lol, by few requests (`Sources::Api`, which stops at the limits and raises `Halted`). After its last reported position an aircraft goes straight on for some seconds (`Position#extrapolated?`).

## [0.1.1] - 2026-12-26

- `Finder` gives the passes of the aircraft over the image of a camera (`#passes`, `Pass#at`), those on it at a time (`#at`), and those whose positions are not sure enough to tell where they are (`#unlocated`).
- `TrackStore#fetch` reads the daily archive of adsb.lol as it comes and keeps the traces near the observer in a file a day; `TrackStore#tracks` gives them for a range of time.
- `Readsb.trace` reads the trace of an aircraft in the JSON of readsb (adsb.lol), `Track#at` gives its position and velocity at any time between the reported ones, `AltitudeCorrection` fills in the altitudes not reported above the ellipsoid, and `Observer#direction` gives the azimuth and the elevation.
- The skeleton of the gem.
