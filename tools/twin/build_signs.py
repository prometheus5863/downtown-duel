"""Real names from OpenStreetMap on the buildings they belong to -> data/twin/signs.json
signs: [x, z, yaw (degrees), width, storey, name, Hindi name, type, x, z of the building's highest corner, religion, building: id, kind, storeys, length of the side, room in front,
distance from the middle of the side]; boards: place names beside the road [x, z, yaw, name, Hindi name, kind]."""
import json, pickle, collections
from common import *
import shapely
from shapely import STRtree
from build_walls import records
R = records(); P = np.array([shapely.make_valid(shapely.Polygon(r[4])) for r in R]); T = STRtree(P); L = [l for l in pickle.load(open(RAW + "/lines.pkl", "rb")) if l["kind"] <= 6]; G = np.array([shapely.LineString(l["p"]) for l in L]); LT = STRtree(G)
m = json.load(open(OUT + "/twin.json")); import zlib
g = np.frombuffer(zlib.decompress(open(OUT + "/ground.bin", "rb").read()), np.float32).reshape(m["d"], m["w"]); hgt = lambda x, z: g[int((z - m["z0"]) / 16 + .5), int((x - m["x0"]) / 16 + .5)]
pl = json.load(open(OUT + "/places.json", encoding="utf8"))["places"]; signs, boards, used, lost = [], [], collections.Counter(), 0
for x, z, k, t, en, hi, *rel in pl:
    if not (en or hi): continue
    q = shapely.points(x, z)
    if k == "place":
        i = LT.nearest(q); s = G[i]
        if s.distance(q) > 400: continue
        d = s.project(q); a = np.array(s.interpolate(d).coords[0]); b = np.array(s.interpolate(min(d + 4, s.length)).coords[0]) if d + 4 < s.length else a * 2 - np.array(s.interpolate(max(d - 4, 0)).coords[0]); v = (b - a) / max(np.hypot(*(b - a)), 0.01); o = a + np.array([-v[1], v[0]]) * (L[i]["w"] / 2 + 1.6)
        boards.append([round(float(o[0]), 1), round(float(o[1]), 1), round(float(np.degrees(np.arctan2(v[0], v[1]))), 1), en or hi, hi, t]); continue
    if k in ("leisure", "natural", "highway", "barrier"): continue
    i = int(T.nearest(q))
    if P[i].distance(q) > 28: lost += 1; continue
    r = R[i][4]; e = r[1] - r[0]; l = float(np.hypot(*e)); n = np.array([-e[1], e[0]]) / l; per = max(int(l // 3.2), 1); s = used[i]; used[i] += 1; slot, st = s % per, s // per
    if st >= max(R[i][1], 1) or l < 1.8: lost += 1; continue
    c = r[0] + e * (slot + 0.5) / per; hc = r[max(range(len(r)), key=lambda j: hgt(*r[j]))]
    signs.append([round(float(c[0] + n[0] * 0.02), 2), round(float(c[1] + n[1] * 0.02), 2), round(float(np.degrees(np.arctan2(n[0], n[1]))), 1), round(min(l / per * 0.92, 6.5), 2), st, en or hi, hi, t if k != "place" else k, round(float(hc[0]), 1), round(float(hc[1]), 1), rel[0] if rel else "", R[i][3], R[i][0], R[i][1], round(l, 2), round(R[i][5], 1), round(abs((slot + 0.5) / per - 0.5) * l, 2)])
json.dump({"signs": signs, "boards": boards}, open(OUT + "/signs.json", "w", encoding="utf8"), ensure_ascii=False, separators=(",", ":")); print("signs on buildings", len(signs), "place boards", len(boards), "no building close by", lost)
