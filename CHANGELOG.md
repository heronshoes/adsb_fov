## [Unreleased]

- `Finder` gives the passes of the aircraft over the image of a camera (`#passes`, `Pass#at`), those on it at a time (`#at`), and those whose positions are not sure enough to tell where they are (`#unlocated`).
- `TrackStore#fetch` reads the daily archive of adsb.lol as it comes and keeps the traces near the observer in a file a day; `TrackStore#tracks` gives them for a range of time.
- `Readsb.trace` reads the trace of an aircraft in the JSON of readsb (adsb.lol), `Track#at` gives its position and velocity at any time between the reported ones, `AltitudeCorrection` fills in the altitudes not reported above the ellipsoid, and `Observer#direction` gives the azimuth and the elevation.
- The skeleton of the gem.
