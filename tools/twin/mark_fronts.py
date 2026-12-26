"""What each building knows about its street: which sides look at one with room in front (bit mask), how much free space there is before the front door,
and roughly since when it stands there. Rewrites buildings.bin: the best street side becomes side 0.
floors byte = storeys | free space in front (0.2 m steps) << 4; spare byte = year - 1834 (an estimate, see below)."""
import json, pickle, struct, zlib
from common import *
import shapely
from shapely import STRtree
m = json.load(open(OUT + "/twin.json")); raw = zlib.decompress(open(OUT + "/buildings.bin", "rb").read()); tw, td = m["tw"], m["td"]; n = tw * td + 1; ix = np.frombuffer(raw[:n * 4], np.uint32)
recs, rings, org = [], [], []
for t in range(tw * td):
    at, end = ix[t] + n * 4, ix[t + 1] + n * 4; o = np.array([(t % tw + m["tx0"]) * TILE, (t // tw + m["tz0"]) * TILE], float)
    while at < end:
        k, f, c, _, nm, _, i = struct.unpack_from("<BBBBHHI", raw, at); recs.append([t, k, f & 15, nm, i]); rings.append(np.frombuffer(raw, np.int16, c * 2, at + 12).reshape(-1, 2) / 16.0 + o); org.append(o); at += 12 + c * 4
N = len(recs); cnt = np.array([len(r) for r in rings]); own = np.repeat(np.arange(N), cnt); start = np.r_[0, np.cumsum(cnt)]; A = np.concatenate(rings); B = np.concatenate([np.roll(r, -1, 0) for r in rings]); e = B - A; ln = np.maximum(np.hypot(*e.T), .01); u = e / ln[:, None]; nor = np.c_[-u[:, 1], u[:, 0]]
poly = shapely.polygons(shapely.linearrings(np.concatenate([np.r_[r, r[:1]] for r in rings]), indices=np.repeat(np.arange(N), cnt + 1))); poly = shapely.make_valid(poly); T = STRtree(poly)


def free(sel, d):
    """is there nothing within d metres in front of these sides?"""
    p, q = A[sel] + u[sel] * np.minimum(.4, ln[sel] * .2)[:, None], B[sel] - u[sel] * np.minimum(.4, ln[sel] * .2)[:, None]; w = nor[sel]
    a, b = T.query(shapely.polygons(np.stack([p + w * .12, q + w * .12, q + w * d, p + w * d], 1)), predicate="intersects"); bad = np.zeros(len(sel), bool); bad[a[own[sel][a] != b]] = True; return ~bad


L = [l for l in pickle.load(open(RAW + "/lines.pkl", "rb")) if l["kind"] <= 6]; G = np.array([shapely.LineString(l["p"]) for l in L]); R = STRtree(G); mid = A + e / 2
wide = np.where(ln > 1.4)[0]; a, _ = R.query(shapely.linestrings(np.stack([mid[wide] + nor[wide] * .3, mid[wide] + nor[wide] * 11], 1)), predicate="intersects"); street = np.zeros(len(A), bool); street[wide[np.unique(a)]] = True
room = np.zeros(len(A))
for d in (.6, 1.0, 1.4, 2.0, 3.0):
    s = wide[room[wide] >= {.6: 0, 1.0: .6, 1.4: 1.0, 2.0: 1.4, 3.0: 2.0}[d]]; ok = free(s, d); room[s[ok]] = d
front = street & (room >= 1.4) & (ln > 2.4)
# the main side: on a street with room in front; else wherever there is most room
score = np.minimum(ln, 12) * (street * 2.0 + 1.0) * np.where(room >= 1.4, 1.0, np.where(room >= 1.0, .45, np.where(room >= .6, .15, .01))); score[start[:-1]] *= 1.25; first = np.array([start[i] + int(np.argmax(score[start[i]:start[i + 1]])) for i in range(N)]) - start[:-1]
# since when: the bazaar and the villages grew outwards. Share of today's buildings standing in a year follows the census of Haldwani-Kathgodam; which ones is a guess
P = json.load(open(OUT + "/places.json", encoding="utf8"))["places"]; c = np.array([p.mean(0) for p in rings]); near = np.hypot(*(c - (1443, 441)).T) / 1.0
for q in P:
    if q[2] == "place" and q[3] in ("village", "hamlet", "suburb", "town"): near = np.minimum(near, 260 + np.hypot(*(c - q[:2]).T) * {"town": 2.2, "suburb": 3.0, "village": 3.4, "hamlet": 6.0}[q[3]])
rng = np.random.default_rng(5); near = near * np.exp(rng.normal(0, .42, N)) * np.array([1.0, .75, 3.5, 1.4, 1.2])[[r[1] for r in recs]]; rank = np.empty(N); rank[np.argsort(near)] = (np.arange(N) + .5) / N
year = np.interp(rank, [0, .0008, .003, .009, .016, .025, .04, .055, .08, .12, .18, .28, .43, .65, .9, 1], [1834, 1840, 1856, 1884, 1901, 1921, 1941, 1951, 1961, 1971, 1981, 1991, 2001, 2011, 2021, 2026]).astype(int)
cells = [[] for _ in range(tw * td)]; turned = 0
for i, (t, k, f, nm, id_) in enumerate(recs):
    s, c_, r = start[i], cnt[i], first[i]; turned += r > 0; q = np.roll(rings[i], -r, 0) - org[i]; mask = sum(1 << j for j in range(min(c_, 16)) if front[s + (j + r) % c_]); cells[t].append(struct.pack("<BBBBHHI", k, f | min(int(room[s + r] / .2 + .5), 15) << 4, c_, year[i] - 1834, nm, mask, id_) + np.round(q * 16).astype(np.int16).tobytes())
at, idx, body = 0, [], []
for q in cells: idx.append(at); b = b"".join(q); body.append(b); at += len(b)
idx.append(at); open(OUT + "/buildings.bin", "wb").write(zlib.compress(np.array(idx, np.uint32).tobytes() + b"".join(body), 9))
r0 = room[start[:-1] + first]; print(N, "buildings; turned", turned, "| room in front:", {d: int((r0 == d).sum()) for d in (0, .6, 1.0, 1.4, 2.0, 3.0)}, "| street sides", int(front.sum()), "| standing in", {y: int((year <= y).sum()) for y in (1850, 1900, 1950, 1980, 2000, 2015)})
