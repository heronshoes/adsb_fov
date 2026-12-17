"""Makes test/fixtures/geodesy/reference.json with PROJ (pyproj).

    python -m venv VENV && VENV/bin/pip install pyproj
    VENV/bin/python test/tools/make_geodesy_reference.py

The directions are from the topocentric (east, north, up) coordinates of PROJ.
The places are made up; no real observer is among them.
"""

import json
import math
import pathlib

import pyproj

OBSERVERS = [(35.68, 139.77, 77.0), (-33.9, 151.2, 20.0), (64.1, -21.9, 110.0), (0.0, 179.95, 5.0)]
OFFSETS = [(0.05, 0.05, 3000.0), (-0.1, 0.2, 11000.0), (0.3, -0.1, 12500.0), (-0.02, -0.01, 600.0),
           (0.0, 0.6, 10000.0), (0.8, 0.0, 9000.0)]


def wrap(lon):
    return (lon + 180.0) % 360.0 - 180.0


cases = []
geocentric = pyproj.Transformer.from_pipeline("+proj=pipeline +step +proj=unitconvert +xy_in=deg +xy_out=rad"
                                              " +step +proj=cart +ellps=WGS84")
for lat0, lon0, h0 in OBSERVERS:
    topocentric = pyproj.Transformer.from_pipeline(
        "+proj=pipeline +step +proj=unitconvert +xy_in=deg +xy_out=rad +step +proj=cart +ellps=WGS84"
        f" +step +proj=topocentric +ellps=WGS84 +lat_0={lat0} +lon_0={lon0} +h_0={h0}")
    for dlat, dlon, height in OFFSETS:
        lat, lon = lat0 + dlat, wrap(lon0 + dlon)
        east, north, up = topocentric.transform(lon, lat, height)
        distance = math.sqrt(east**2 + north**2 + up**2)
        cases.append({
            "observer": {"lat": lat0, "lon": lon0, "height_m": h0},
            "target": {"lat": lat, "lon": lon, "height_m": height},
            "ecef_m": list(geocentric.transform(lon, lat, height)),
            "az_deg": math.degrees(math.atan2(east, north)) % 360.0,
            "el_deg": math.degrees(math.asin(up / distance)),
            "range_m": distance,
        })

path = pathlib.Path(__file__).parents[1] / "fixtures/geodesy/reference.json"
path.write_text(json.dumps({"note": f"made by test/tools/make_geodesy_reference.py with pyproj {pyproj.__version__}"
                                    f" (PROJ {pyproj.proj_version_str})", "cases": cases}, indent=1) + "\n")
