"""Real land -> game grid. Needs the two source files (not in the repo, see docs/WORLD.md):
  python tools/geo/make_haldwani.py <dem.npy or Copernicus tile .tif> <osm.json> <out dir>
Writes haldwani.npz: real elevation and land use of the Haldwani area, squeezed onto the game's 1200 m map.
Elevation: Copernicus DEM GLO-30. Land use, rivers, roads: OpenStreetMap contributors, ODbL 1.0."""
import json, struct, sys, zlib
import numpy as np
from PIL import Image, ImageDraw

SPAN, N = 1200.0, 300
# The squeeze: real latitude / longitude -> game z / x. Haldwani's centre is the game's Downtown (0, 0).
LAT = [(28.99, 640), (29.028, 555), (29.068, 460), (29.1102, 350), (29.1242, 292), (29.1404, 232), (29.2145, 0), (29.2662, -205), (29.35, -375), (29.385, -480), (29.42, -590), (29.45, -660)]
LON = [(79.24, -660), (79.35, -430), (79.459, -235), (79.5279, 0), (79.5437, 40), (79.5558, 85), (79.62, 260), (79.76, 660)]
def to_game(lat, lon): return (float(np.interp(lon, *zip(*LON))), float(np.interp(lat, *zip(*LAT))))

def read_dem(path):
    if path.endswith(".npy"): return np.load(path)
    b = open(path, "rb").read(); off = struct.unpack("<I", b[4:8])[0]; T = {}
    for i in range(struct.unpack("<H", b[off:off + 2])[0]):
        tag, typ, cnt, val = struct.unpack("<HHI4s", b[off + 2 + 12 * i:off + 14 + 12 * i])
        if typ not in (3, 4): continue
        l = cnt * (2 if typ == 3 else 4); raw = val[:l] if l <= 4 else b[struct.unpack("<I", val)[0]:][:l]
        T[tag] = struct.unpack("<%d%s" % (cnt, "H" if typ == 3 else "I"), raw)
    W, H, t = T[256][0], T[257][0], T[322][0]; A = np.zeros((H, W), np.float32); k = 0
    for y in range(0, H, t):                                   # deflate, floating point predictor
        for x in range(0, W, t):
            q = np.frombuffer(zlib.decompress(b[T[324][k]:T[324][k] + T[325][k]]), np.uint8).reshape(t, t * 4); k += 1
            q = np.cumsum(q, axis=1, dtype=np.uint8).reshape(t, 4, t)[:, ::-1].transpose(0, 2, 1).copy().view("<f4")[..., 0]
            A[y:y + t, x:x + t] = q[:H - y, :W - x]
    return A

if __name__ == "__main__":
    dem = read_dem(sys.argv[1]); els = json.load(open(sys.argv[2], encoding="utf8"))["elements"]
    c = (np.arange(N) + 0.5) * SPAN / N - SPAN / 2
    lat = np.interp(c, *zip(*[(z, a) for a, z in LAT[::-1]])); lon = np.interp(c, *zip(*[(x, a) for a, x in LON]))
    H = dem.shape[0]; r = np.clip(((30 - lat) * H).astype(int), 6, H - 7); q = np.clip(((lon - 79) * H).astype(int), 6, H - 7)
    elev = np.mean([dem[np.ix_(np.clip(r + a, 0, H - 1), np.clip(q + b, 0, H - 1))] for a in (-6, -3, 0, 3, 6) for b in (-6, -3, 0, 3, 6)], axis=0)
    out = {"elev": elev.astype(np.int16)}
    big = 4; px = lambda la, lo: tuple((v / SPAN + 0.5) * N * big for v in to_game(la, lo))
    masks = {k: Image.new("L", (N * big, N * big)) for k in ("forest", "farmland", "orchard", "town", "industry", "quarry", "water")}
    CLASS = {("landuse", "forest"): "forest", ("natural", "wood"): "forest", ("landuse", "farmland"): "farmland", ("landuse", "orchard"): "orchard", ("landuse", "residential"): "town",
             ("landuse", "industrial"): "industry", ("landuse", "quarry"): "quarry", ("natural", "water"): "water"}
    lines = {}
    for e in els:
        t = e.get("tags", {})
        for (k, v), name in CLASS.items():
            if t.get(k) != v: continue
            for ring in ([e["geometry"]] if "geometry" in e else [m["geometry"] for m in e.get("members", []) if m.get("role") == "outer" and "geometry" in m]):
                if len(ring) > 2: ImageDraw.Draw(masks[name]).polygon([px(p["lat"], p["lon"]) for p in ring], fill=255)
        if "geometry" not in e: continue
        key = "highway" if t.get("ref") == "NH109" else "rail" if t.get("railway") == "rail" and not t.get("service") else "canal" if t.get("waterway") == "canal" else \
              "gaula" if t.get("name") in ("Gaula", "Gola River") else "river" if t.get("waterway") in ("river", "stream") and t.get("name") else None
        if key: lines.setdefault(key, []).append([to_game(p["lat"], p["lon"]) for p in e["geometry"]])
    for k, im in masks.items(): out[k] = np.asarray(im.resize((N, N), Image.BOX))
    np.savez_compressed(sys.argv[3] + "/haldwani.npz", **out)
    json.dump({k: [[[round(x), round(z)] for x, z in l] for l in v] for k, v in lines.items()}, open(sys.argv[3] + "/haldwani_lines.json", "w"), separators=(",", ":"))
    print({k: round(float((v > 127).mean()), 3) for k, v in out.items() if k != "elev"}, {k: len(v) for k, v in lines.items()})
