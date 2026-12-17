# Tools

Tools for checking AdsbFov against real data. They are not a part of the gem.

## recorded_lights

Compares the passes with the lights found in recorded videos: how far each light is from
the nearest pass, across its way on the image [px] and along it [s]. The same lights some
minutes earlier and later are the control, and so are those of other kinds (satellites).

```bash
ruby -Ilib -I../sat_fov/lib tools/recorded_lights/check.rb SITE.json LIGHTS.jsonl [DIR]
```

- It needs sat_fov for the cameras, and the tracks of the days (`TrackStore#fetch`) in DIR (default: that of
  `TrackStore`).
- `SITE.json`: `{"lat": 35.68, "lon": 139.77, "elev": 40, "geoid": 37}`, the heights in m:
  above the sea level, and of the geoid.
- `LIGHTS.jsonl`: a light a line,
  `{"id": "...", "class": "aircraft", "camera": "camera.json", "points": [["2026-12-04T19:00:00.000+09:00", x, y], ...]}`.
  The class is what was seen by eye; `camera` is a file of `SatFov::Camera.load`.

A light and a pass agree within 6 px and 2 s, in the median over the points of the light.
