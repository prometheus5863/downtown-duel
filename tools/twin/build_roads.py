"""Roads, railways, streams, power lines, walls, tree rows and named places -> data/twin/{lines.bin, places.json}, geo_raw/lines.pkl
Every line is cut at the 256 m tiles so each tile can be built alone. The strip between the two carriageways of a main road becomes a line of
its own (kind 9), as wide as the gap on the map, open where another road crosses."""
import json, pickle, struct, zlib, collections
from common import *
import shapely
from shapely import LineString, Point, STRtree
els = json.load(open(RAW + "/osm/area.json", encoding="utf8"))["elements"]
KIND = {"trunk": 0, "primary": 1, "secondary": 2, "tertiary": 3, "unclassified": 4, "residential": 5, "living_street": 5, "service": 6, "track": 7, "path": 8, "footway": 8, "pedestrian": 6, "steps": 8, "road": 5,
        "trunk_link": 2, "primary_link": 3, "secondary_link": 3, "tertiary_link": 4, "construction": 7, "rail": 10, "stream": 12, "canal": 13, "drain": 14, "line": 16, "wall": 17, "fence": 18, "tree_row": 19}
WIDTH = {0: 7.5, 1: 7.0, 2: 6.5, 3: 5.5, 4: 4.5, 5: 3.8, 6: 3.4, 7: 3.0, 8: 1.4, 10: 3.2, 12: 3.0, 13: 5.0, 14: 1.2, 16: 0, 17: 0.2, 18: 0.1, 19: 0}
names, name_id, lines = [""], {"": 0}, []
def nid(n):
    if n not in name_id: name_id[n] = len(names); names.append(n)
    return name_id[n]
def geom(e): return np.c_[to_world([p["lon"] for p in e["geometry"]], [p["lat"] for p in e["geometry"]])]
for e in els:
    t = e.get("tags", {})
    if e["type"] != "way" or len(e.get("geometry", [])) < 2: continue
    k = next((t[a] for a in ("highway", "railway", "waterway", "power", "barrier", "natural") if t.get(a) in KIND), None)
    if k is None or t.get("tunnel") == "yes" and "highway" in t: continue
    kind = KIND[k]; w = WIDTH[kind]
    try: lanes = int(t.get("lanes", 0))
    except ValueError: lanes = 0
    if kind <= 5 and lanes: w = max(w, lanes * 3.4)
    paved = 0 if t.get("surface") in ("unpaved", "ground", "dirt", "gravel", "earth", "sand") or kind in (7, 8) else 1
    bridge = 1 if t.get("bridge") not in (None, "no") else 0
    lines.append(dict(kind=kind, w=w, name=nid(t.get("name:en") or t.get("name") or ""), flags=paved | bridge << 1 | (t.get("oneway") == "yes") << 2, p=geom(e)))
pickle.dump(lines, open(RAW + "/lines.pkl", "wb"))
def medians():
    one = [l for l in lines if l["kind"] <= 4 and l["flags"] & 4]; ln = [LineString(l["p"]) for l in one]; tree = STRtree(ln); out = []
    rest = [l for l in lines if l["kind"] <= 6 and len(l["p"]) > 1]; rl = [LineString(l["p"]) for l in rest]; rt = STRtree(rl)
    def way(g, d):
        a, b = g.interpolate(max(d - 1, 0)), g.interpolate(min(d + 1, g.length)); t = np.array([b.x - a.x, b.y - a.y]); return t / max(np.hypot(*t), 1e-6)
    for i, l in enumerate(one):
        if l["flags"] & 2: continue
        run = []
        for d in np.arange(1.0, ln[i].length, 3.0):
            p = ln[i].interpolate(d); u = way(ln[i], d); right = np.array([-u[1], u[0]]); best, who, at = 99.0, -1, None
            for j in tree.query(p.buffer(20)):
                c = ln[j].interpolate(ln[j].project(p)); v = np.array([c.x - p.x, c.y - p.y]); dist = float(np.hypot(*v))
                if j != i and 1 < dist < best and v @ right > 0.9 * dist and way(ln[j], ln[j].project(p)) @ u < -0.8: best, who, at = dist, j, v / dist
            ok = who > i and not one[who]["flags"] & 2; gap = best - (l["w"] + one[who]["w"]) / 2 if ok else 0
            if ok and -1.2 < gap < 8:
                m = Point(np.array([p.x, p.y]) + at * (l["w"] / 2 + gap / 2))
                for k in rt.query(m.buffer(12)):
                    if rest[k]["flags"] & 4 and abs(way(rl[k], rl[k].project(m)) @ u) > 0.8: continue
                    if rl[k].distance(m) < rest[k]["w"] / 2 + 2.6: ok = False; break
            else: ok = False
            if ok: run.append((m.x, m.y, float(np.clip(gap - 0.2, 0.9, 6.0))))
            if run and (not ok or abs(run[-1][2] - run[0][2]) > 0.7 or d + 3.0 >= ln[i].length):
                if len(run) >= 5: out.append(dict(kind=9, w=float(np.median([r[2] for r in run])), name=0, flags=1, p=np.array(LineString([r[:2] for r in run]).simplify(0.12).coords)))
                run = run[-1:] if ok else []
    return out
med = medians(); print(len(med), "dividers,", round(sum(LineString(m["p"]).length for m in med) / 1000, 1), "km"); lines = lines + med
tiles = collections.defaultdict(list); npt = 0
def add(l, pts, s0, whole):
    """pts of one stretch inside a tile -> record"""
    global npt
    c = pts.mean(axis=0); tx, tz = int(c[0] // TILE), int(c[1] // TILE)
    if not (TX0 <= tx < TX1 and TZ0 <= tz < TZ1): return
    q = np.round((pts - [tx * TILE, tz * TILE]) * 16).astype(np.int64); q = np.clip(q, -32000, 32000).astype(np.int16); npt += len(q)
    tiles[tx, tz].append(struct.pack("<BBHHHf", l["kind"], l["flags"], int(l["w"] * 100), l["name"], len(q), s0) + q.tobytes())
for l in lines:
    p = l["p"]; seg = np.hypot(*np.diff(p, axis=0).T); keep = np.r_[True, seg > 0.05]; p = p[keep]
    if len(p) < 2: continue
    out, s = [p[0]], 0.0; start = 0.0
    if l["flags"] & 2:                                        # a bridge stays in one piece
        add(l, p, 0.0, True); continue
    for a, b in zip(p, p[1:]):
        L = float(np.hypot(*(b - a))); cuts = set()
        for ax in (0, 1):
            lo, hi = sorted((a[ax] / TILE, b[ax] / TILE))
            for g in range(int(np.floor(lo)) + 1, int(np.ceil(hi))): cuts.add((g * TILE - a[ax]) / (b[ax] - a[ax]))
        for c in sorted(c for c in cuts if 1e-6 < c < 1 - 1e-6):
            q = a + (b - a) * c; out.append(q); add(l, np.array(out), start, False); start = s + L * c; out = [q]
        s += L; out.append(b)
    if len(out) > 1: add(l, np.array(out), start, False)
W, D = TX1 - TX0, TZ1 - TZ0; index = np.zeros(W * D + 1, np.uint32); body = bytearray()
for i in range(W * D):
    index[i] = len(body)
    for r in tiles.get((i % W + TX0, i // W + TZ0), []): body += r
index[-1] = len(body); raw = index.tobytes() + bytes(body); os.makedirs(OUT, exist_ok=True)
open(OUT + "/lines.bin", "wb").write(zlib.compress(raw, 9))
places = []
for e in els:
    t = e.get("tags", {}); n = t.get("name:en") or t.get("name")
    k = next((a for a in ("place", "amenity", "shop", "office", "tourism", "historic", "leisure", "railway", "healthcare") if a in t), None)
    if not k or (not n and t.get("amenity") not in ("place_of_worship", "fuel", "school", "atm")): continue
    if e["type"] == "node": x, z = to_world(e["lon"], e["lat"])
    elif "bounds" in e: x, z = to_world((e["bounds"]["minlon"] + e["bounds"]["maxlon"]) / 2, (e["bounds"]["minlat"] + e["bounds"]["maxlat"]) / 2)
    else: continue
    if X0 < x < X1 and Z0 < z < Z1: places.append([round(float(x), 1), round(float(z), 1), k, t[k], n or "", t.get("name:hi", ""), t.get("religion", "")])
old = json.load(open(OUT + "/places.json", encoding="utf8")) if os.path.exists(OUT + "/places.json") else {}
old.update(names=names, places=places); json.dump(old, open(OUT + "/places.json", "w", encoding="utf8"), ensure_ascii=False, separators=(",", ":"))
meta = OUT + "/twin.json"; m = json.load(open(meta)) if os.path.exists(meta) else {"size": {}}
m["size"]["lines"] = len(raw); m.update(tx0=TX0, tz0=TZ0, tw=W, td=D, tile=TILE); json.dump(m, open(meta, "w"))
print(len(lines), "lines,", npt, "points,", len(names), "street names,", len(places), "places,", round(os.path.getsize(OUT + "/lines.bin") / 1e6, 2), "MB")
print(collections.Counter(p[2] for p in places))
