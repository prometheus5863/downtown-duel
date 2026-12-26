"""Merges the outlines, faces each building to its street, picks type and storeys -> data/twin/buildings.bin
Real: outline, position, named buildings. Estimated: storeys, type, colours (no open source has them)."""
import json, pickle, struct, sys, time, zlib, collections
from common import *
import shapely
from shapely import STRtree
from shapely.geometry.polygon import orient
t0 = time.time(); B = pickle.load(open(RAW + "/buildings.pkl", "rb")); lines = pickle.load(open(RAW + "/lines.pkl", "rb"))
G = np.array(B["g"]); conf = np.array(B["conf"]); M = np.array(B["m"]); O = np.array(B["o"])
def bigger(a): return shapely.area(a)
G = shapely.make_valid(G); M = shapely.make_valid(M); O = shapely.make_valid(O)
ok = (conf > 0.65) & (shapely.area(G) > 7) & (shapely.get_type_id(G) == 3); G = G[ok]
M = M[(shapely.area(M) > 12) & (shapely.get_type_id(M) == 3)]; keepo = shapely.get_type_id(O) == 3; O = O[keepo]; tags = [t for t, k in zip(B["tags"], keepo) if k]
def free(new, old, share):                       # those of `new` that mostly don't lie on something in `old`
    a, b = STRtree(old).query(new, predicate="intersects"); cov = np.zeros(len(new))
    np.add.at(cov, a, shapely.area(shapely.intersection(new[a], old[b]))); return cov < share * shapely.area(new)
G2 = G[free(G, O, 0.25)]; base = np.r_[O, G2]; M2 = M[free(M, base, 0.15)]
P = np.r_[base, M2]; src = np.r_[np.zeros(len(O), int), np.ones(len(G2), int), np.full(len(M2), 2)]
tag = {i: tags[i] for i in range(len(O))}; print("osm", len(O), "+ google", len(G2), "+ microsoft", len(M2), "=", len(P), "%.0f s" % (time.time() - t0), flush=True)
# streets: cut buildings back that stand on a road
road = [l for l in lines if l["kind"] <= 7]; RL = np.array([shapely.LineString(l["p"]) for l in road]); RW = np.array([l["w"] / 2 for l in road]); RK = np.array([l["kind"] for l in road])
rail = np.array([shapely.LineString(l["p"]) for l in lines if l["kind"] == 10])
buf = shapely.buffer(np.r_[RL, rail], np.r_[np.minimum(RW, 3.2) + 0.3, np.full(len(rail), 2.2)], cap_style="flat", join_style="mitre"); T = STRtree(buf)
a, b = T.query(P, predicate="intersects"); cut = collections.defaultdict(list)
for i, j in zip(a, b): cut[i].append(j)
drop = np.zeros(len(P), bool)
for i, js in cut.items():
    q = P[i].difference(shapely.union_all(buf[js])); q = max(q.geoms, key=lambda g: g.area) if hasattr(q, "geoms") and len(q.geoms) else q
    if q.is_empty or q.geom_type != "Polygon" or q.area < 0.45 * P[i].area or q.area < 7: drop[i] = src[i] > 0
    else: P[i] = q
P = shapely.simplify(P, 0.35, preserve_topology=True); drop |= shapely.get_type_id(P) != 3; print("on roads:", len(cut), "cut back,", int(drop.sum()), "dropped", "%.0f s" % (time.time() - t0), flush=True)
C = shapely.centroid(P); cx, cz = shapely.get_x(C), shapely.get_y(C); area = shapely.area(P)
drop |= ~((cx > X0) & (cx < X1) & (cz > Z0) & (cz < Z1))
# the nearest street and the nearest main street of each building
near = STRtree(RL).query_nearest(C, max_distance=120, all_matches=False); ns = np.full(len(P), -1); ns[near[0]] = near[1]
main = np.where(RK <= 3)[0]; mr = STRtree(RL[main]).query_nearest(P, max_distance=16, all_matches=False); on_main = np.zeros(len(P), bool); on_main[mr[0]] = True
pl = json.load(open(OUT + "/places.json", encoding="utf8")); shops = np.array([p[:2] for p in pl["places"] if p[2] == "shop" or p[3] in ("bank", "restaurant", "pharmacy", "fast_food", "cafe", "atm")])
D = STRtree(shapely.points(shops)); q = D.query(C, predicate="dwithin", distance=130); shopden = np.bincount(q[0], minlength=len(P))
q = STRtree(C[~drop]).query(C, predicate="dwithin", distance=90); dens = np.bincount(q[0], minlength=len(P)); print("measured %.0f s" % (time.time() - t0), flush=True)
use = json.load(open(RAW + "/osm/area.json", encoding="utf8"))["elements"]; ind = [shapely.Polygon(np.c_[to_world([p["lon"] for p in e["geometry"]], [p["lat"] for p in e["geometry"]])]) for e in use if e["type"] == "way" and e.get("tags", {}).get("landuse") == "industrial" and len(e.get("geometry", [])) > 3]
in_ind = np.zeros(len(P), bool); in_ind[STRtree(C).query(shapely.make_valid(np.array(ind)), predicate="contains")[1]] = True
rng = np.random.default_rng(29); r1, r2, r3 = rng.random((3, len(P)))
city = np.clip((dens - 25) / 90, 0, 1); kind = np.zeros(len(P), int)
kind[(r1 < 0.09) & (area > 25) & (area < 220)] = 2                                                      # unplastered brick, common everywhere
kind[(on_main & (r2 < 0.35 + 0.65 * city)) | (shopden > 3) & (r2 < 0.45)] = 1
kind[(area < 17) & (kind == 0) | in_ind & (area > 150) | (area > 420) & (dens < 14)] = 3
kind[(area > 650) & (kind != 3)] = 4
HALL = {"school", "college", "university", "hospital", "train_station", "dormitory", "government", "public", "stadium", "kindergarten"}
fl = 1 + (r3 < 0.30 + 0.45 * city) + (r3 < 0.32 * city) + ((r3 < 0.12 * city) & (area > 90)) + ((kind == 1) & (r1 > 0.6) & (city > 0.5))
fl[(kind == 3)] = 1 + (area[kind == 3] > 700); fl[(kind == 4)] = np.maximum(fl[kind == 4], 2); fl[area < 30] = np.minimum(fl[area < 30], 1 + (r3[area < 30] < 0.35 * city[area < 30]))
names, name_id = [""], {}
def nid(n): return name_id.setdefault(n, names.append(n) or len(names) - 1) if n else 0
name = np.zeros(len(P), int)
for i, t in tag.items():
    b = t.get("building"); name[i] = nid(t.get("name:en") or t.get("name") or "")
    if b in HALL or t.get("amenity") in HALL: kind[i] = 4; fl[i] = max(fl[i], 2)
    if b in ("warehouse", "industrial", "shed", "garage"): kind[i] = 3
    try: fl[i] = max(1, min(14, int(float(t["building:levels"]))))
    except (KeyError, ValueError): pass
W, Dp = TX1 - TX0, TZ1 - TZ0; cells = collections.defaultdict(list); nv = 0; tcx, tcz = (cx // TILE).astype(int), (cz // TILE).astype(int)
for i in np.where(~drop)[0]:
    r = shapely.get_coordinates(orient(P[i], -1).exterior)[:-1]
    if len(r) > 40: r = shapely.get_coordinates(orient(P[i].simplify(1.2), -1).exterior)[:-1]
    if len(r) < 3 or len(r) > 60: continue
    if ns[i] >= 0:                                 # the longest side that looks at the street goes first
        c = np.array([cx[i], cz[i]]); L = RL[ns[i]]; f = np.array(L.interpolate(L.project(C[i])).coords[0]) - c; f /= np.hypot(*f) + 1e-6
        e = np.roll(r, -1, 0) - r; l = np.hypot(*e.T); out = np.c_[-e[:, 1], e[:, 0]] / l[:, None]; k = int(np.argmax((out @ f) * np.minimum(l, 9) - 0.0)); r = np.roll(r, -k, 0)
    t = np.array([tcx[i] * TILE, tcz[i] * TILE]); q = np.clip(np.round((r - t) * 16), -32000, 32000).astype(np.int16); nv += len(q)
    cells[tcx[i], tcz[i]].append(struct.pack("<BBBBHHI", kind[i], fl[i], len(q), 0, name[i], 0, i) + q.tobytes())
index = np.zeros(W * Dp + 1, np.uint32); body = bytearray()
for i in range(W * Dp):
    index[i] = len(body)
    for r in cells.get((i % W + TX0, i // W + TZ0), []): body += r
index[-1] = len(body); raw = index.tobytes() + bytes(body); open(OUT + "/buildings.bin", "wb").write(zlib.compress(raw, 9)); pl["buildings"] = names
json.dump(pl, open(OUT + "/places.json", "w", encoding="utf8"), ensure_ascii=False, separators=(",", ":")); m = json.load(open(OUT + "/twin.json")); m["size"]["buildings"] = len(raw); json.dump(m, open(OUT + "/twin.json", "w"))
np.savez_compressed(RAW + "/footprints.npz", x=cx[~drop], z=cz[~drop], area=area[~drop]); pickle.dump(P[~drop], open(RAW + "/final_buildings.pkl", "wb"))
print("buildings", int((~drop).sum()), "corners", nv, "| kinds", np.bincount(kind[~drop]), "| storeys", np.bincount(fl[~drop]), "| named", len(names) - 1, "| busiest tile", max(len(c) for c in cells.values()), "| %.1f MB, %.0f s" % (os.path.getsize(OUT + "/buildings.bin") / 1e6, time.time() - t0))
