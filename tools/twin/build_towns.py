"""Where the simulated towns (data/world.json) really stand on the map: market street, places to walk, and a real house for every family
-> data/twin/towns.json {town: {name, pos, r, market, walk [[x, z]], plots [[x, z, yaw]]}}. Towns outside the map (Nainital, Bhimtal, ...) are left out."""
import json, pickle, zlib
from common import *
import shapely
from shapely import STRtree
AT = {"haldwani": (1419, 443, 260, None), "kathgodam": (3054, -5274, 700, None), "kusumkhera": (-1020, -90, 500, None), "mandi": (1057, 2580, 450, "Naveen Mandi"), "bhotia": (1083, 287, 160, "Bhotia Parao"),
      "gaulapar": (4968, 2057, 800, None), "fatehpur": (-5740, -4677, 900, None), "motahaldu": (662, 8640, 350, None), "lalkuan": (141, 16674, 900, None)}
W = json.load(open(os.path.join(OUT, "..", "world.json"), encoding="utf8"))["towns"]; m = json.load(open(OUT + "/twin.json")); tw, td = m["tw"], m["td"]; n = tw * td + 1
raw = zlib.decompress(open(OUT + "/buildings.bin", "rb").read()); ix = np.frombuffer(raw[:n * 4], np.uint32); B = []
for t in range(tw * td):
    at, end = ix[t] + n * 4, ix[t + 1] + n * 4; o = ((t % tw + TX0) * TILE, (t // tw + TZ0) * TILE)
    while at < end:
        c = raw[at + 2]; f = int.from_bytes(raw[at + 6:at + 8], "little"); q = np.frombuffer(raw[at + 12:at + 20], np.int16).reshape(2, 2) / 16.0 + o; B.append((raw[at], c, f, *q[0], *q[1], int.from_bytes(raw[at + 4:at + 6], "little"))); at += 12 + c * 4
B = np.array(B); kind, front = B[:, 0], B[:, 2].astype(int); a, b = B[:, 3:5], B[:, 5:7]; mid = (a + b) / 2; e = b - a; l = np.maximum(np.hypot(*e.T), .01); out = np.c_[-e[:, 1], e[:, 0]] / l[:, None]
shops = mid[(kind == 1)]; S = STRtree(shapely.points(shops)); L = [q for q in pickle.load(open(RAW + "/lines.pkl", "rb")) if q["kind"] <= 6]; G = np.array([shapely.LineString(q["p"]) for q in L]); T = STRtree(G); res, used = {}, set()
for k, (x, z, far, name) in AT.items():
    c = np.array([x, z], float); s = shops[np.hypot(*(shops - c).T) < far]; den = np.bincount(S.query(shapely.points(s), predicate="dwithin", distance=45)[0], minlength=len(s)) if len(s) else np.zeros(0)
    best = s[np.argmax(den - np.hypot(*(s - c).T) / far * den.max() * 0.7)] if len(s) else c
    i = int(T.nearest(shapely.Point(best))); g = G[i]; w = L[i]["w"] / 2; at = g.project(shapely.Point(best)); p = np.array(g.interpolate(at).coords[0]); u = np.array(g.interpolate(min(at + 2, g.length)).coords[0]) - np.array(g.interpolate(max(at - 2, 0)).coords[0]); u /= max(np.hypot(*u), .01); nn = np.array([-u[1], u[0]]); nn = nn if (best - p) @ nn > 0 else -nn; market = p + nn * (w + 0.9)
    walk = []                                          # along the market street and what joins it, on its edges
    for j in T.query(shapely.Point(p).buffer(115)):
        for d in np.arange(4, G[j].length - 2, 9.0):
            q = np.array(G[j].interpolate(d).coords[0]); v = np.array(G[j].interpolate(d + 1).coords[0]) - q; v /= max(np.hypot(*v), .01)
            for sd in (1, -1):
                r = q + np.array([-v[1], v[0]]) * sd * (L[j]["w"] / 2 + 0.5); dist = np.hypot(*(r - market))
                if dist < 105: walk.append((dist + (0 if j == i else 45), *r))
    walk.sort(); keep = []
    for q in walk:
        if all(np.hypot(q[1] - v[0], q[2] - v[1]) > 13 for v in keep): keep.append(q[1:])
        if len(keep) == 16: break
    ok = np.where((kind == 0) & (front & 1 == 1) & (l > 3.5) & (B[:, 7] == 0))[0]; ok = ok[np.argsort(np.hypot(*(mid[ok] - market).T))]; plots = []
    for j in ok:
        if j in used: continue
        used.add(j); q = mid[j] - out[j] * 2.0; plots.append([round(float(q[0]), 1), round(float(q[1]), 1), round(float(np.arctan2(out[j][0], out[j][1])), 3)])
        if len(plots) >= len(W[k]["plots"]): break
    res[k] = {"name": name or W[k]["name"], "pos": [round(float(market[0]), 1), round(float(market[1]), 1)], "r": 200, "market": [round(float(v), 1) for v in market], "walk": [[round(float(v), 1) for v in q] for q in keep], "plots": plots}
    print(k, res[k]["name"], res[k]["pos"], "street:", L[i]["name"], "shops near", int(den.max()) if len(den) else 0, "walk", len(keep), "houses", len(plots), "furthest %.0f m" % np.hypot(*(np.array(plots[-1][:2]) - market)))
json.dump(res, open(OUT + "/towns.json", "w", encoding="utf8"), ensure_ascii=False, separators=(",", ":"))
