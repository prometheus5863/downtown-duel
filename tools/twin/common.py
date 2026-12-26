"""Shared by the real-size Haldwani tools. World frame: UTM zone 44 N metres, moved so that Haldwani's centre is (0, 0);
x = east, z = south (Godot), 1 unit = 1 metre."""
import os, numpy as np
RAW = os.path.join(os.path.dirname(__file__), "..", "..", "geo_raw")
OUT = os.path.join(os.path.dirname(__file__), "..", "..", "data", "twin")
LAT0, LON0 = 29.2183, 79.5130
TILE = 256
# area in tiles: x from -36 to 42 (19.97 km), z from -42 to 74 (29.7 km)
TX0, TX1, TZ0, TZ1 = -36, 42, -42, 74
X0, X1, Z0, Z1 = TX0 * TILE, TX1 * TILE, TZ0 * TILE, TZ1 * TILE
from pyproj import Transformer
_t = Transformer.from_crs(4326, 32644, always_xy=True)
E0, N0 = (round(v) for v in _t.transform(LON0, LAT0))
def to_world(lon, lat):
    e, n = _t.transform(np.asarray(lon, float), np.asarray(lat, float)); return np.asarray(e) - E0, N0 - np.asarray(n)
def to_lonlat(x, z): return _t.transform(np.asarray(x, float) + E0, N0 - np.asarray(z, float), direction="INVERSE")
