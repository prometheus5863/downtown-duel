"""Building outlines of our area from the three sources -> geo_raw/buildings.pkl  (python clip_buildings.py)"""
import csv, gzip, io, json, pickle, sys, time
from concurrent.futures import ProcessPoolExecutor
from common import *
import shapely
from shapely import STRtree
csv.field_size_limit(10**9)
lo0, la0 = to_lonlat(X0, Z1); lo1, la1 = to_lonlat(X1, Z0); lo0, lo1, la0, la1 = float(lo0) - .003, float(lo1) + .003, float(la0) - .003, float(la1) + .003
def poly(ring):
    a = np.asarray(ring, float); x, z = to_world(a[:, 0], a[:, 1]); return shapely.Polygon(np.c_[x, z])
def google():
    out = []
    with gzip.open(RAW + "/google/39b_buildings.csv.gz", "rt") as f:
        next(f)
        for l in f:
            i = l.index(","); la = float(l[:i])
            if la0 < la < la1:
                j = l.index(",", i + 1); lo = float(l[i + 1:j])
                if lo0 < lo < lo1: out.append(l)
    return out
def ms(q):
    out = []
    with gzip.open(RAW + "/microsoft/%s.csv.gz" % q, "rt") as f:
        for l in f:
            d = json.loads(l); r = d["geometry"]["coordinates"][0]
            if lo0 < r[0][0] < lo1 and la0 < r[0][1] < la1: out.append((r, d["properties"].get("height", -1), d["properties"].get("confidence", -1)))
    return out
if __name__ == "__main__":
    t = time.time()
    with ProcessPoolExecutor(3) as ex: g, m0, m1 = [f.result() for f in (ex.submit(google), ex.submit(ms, "123130200"), ex.submit(ms, "123130201"))]
    print("google rows", len(g), "microsoft", len(m0) + len(m1), "%.0f s" % (time.time() - t), flush=True)
    G = []; conf = []
    for r in csv.reader(g):
        w = r[4]; p = shapely.from_wkt(w); 
        for q in (p.geoms if p.geom_type == "MultiPolygon" else [p]): G.append(poly(shapely.get_coordinates(q.exterior))); conf.append(float(r[3]))
    M = [poly(r) for r, h, c in m0 + m1]; mh = np.array([h for r, h, c in m0 + m1])
    print("microsoft with a height:", int((mh > 0).sum()), "google confidence", np.percentile(conf, [5, 25, 50, 75]).round(2))
    O = []; tags = []
    for e in json.load(open(RAW + "/osm/area.json", encoding="utf8"))["elements"]:
        if "building" in e.get("tags", {}) and e["type"] == "way" and len(e.get("geometry", [])) > 3:
            O.append(poly([(p["lon"], p["lat"]) for p in e["geometry"]])); tags.append(e["tags"])
    pickle.dump({"g": G, "conf": conf, "m": M, "mh": mh, "o": O, "tags": tags}, open(RAW + "/buildings.pkl", "wb"))
    A = shapely.area(np.array(G)); print("google", len(G), "area median", np.median(A).round(), "total km2", (A.sum() / 1e6).round(2), "| microsoft", len(M), "| osm", len(O), "%.0f s" % (time.time() - t))
