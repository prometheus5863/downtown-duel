"""Compound walls (estimated: open map data has only 23 walls): houses with free ground around them get a plot that keeps clear of streets and
neighbours. -> data/twin/walls.bin: per tile, per plot: corners u8, style u8 (0 plastered, 1 brick, 2 hedge), height u8 (0.1 m), house paint seed u8,
gate side u8 (255 none), open u8 (1 = a run of wall that ends at the house, 0 = goes all round), then corners as int16 x, z in 1/16 m."""
import json, pickle, struct, time, zlib, collections, sys
from concurrent.futures import ProcessPoolExecutor
from common import *
import shapely
from shapely import STRtree
from shapely.geometry.polygon import orient
def records():
    m = json.load(open(OUT + "/twin.json")); raw = zlib.decompress(open(OUT + "/buildings.bin", "rb").read()); tw, td = m["tw"], m["td"]; n = tw * td + 1; ix = np.frombuffer(raw, np.uint32, n); out = []
    for t in range(tw * td):
        at, end = ix[t] + n * 4, ix[t + 1] + n * 4; ox, oz = (t % tw + m["tx0"]) * TILE, (t // tw + m["tz0"]) * TILE
        while at < end:
            k, f, c, _, nm, _, i = struct.unpack_from("<BBBBHHI", raw, at); at += 12; r = np.frombuffer(raw, np.int16, c * 2, at).reshape(-1, 2) / 16.0 + (ox, oz); at += c * 4; out.append((k, f & 15, nm, i, r, (f >> 4) * 0.2))
    return out
def job(a):
    lo, hi = a; global D
    if D is None: D = load()
    R, P, T, RB, RT = D; rng = np.random.default_rng(lo + 5); out = []
    for i in range(lo, hi):
        k, f, nm, bid, r = R[i][:5]; u = rng.random(3)
        if k == 1 or k == 3 or u[0] > (0.72 if k == 0 else 0.4 if k == 2 else 0.95): continue
        p = P[i]; ar = p.area
        if ar < 32: continue
        d = 1.6 + 2.6 * u[1] if k != 4 else 7 + 6 * u[1]; y = shapely.buffer(shapely.minimum_rotated_rectangle(p) if p.area > 0.75 * shapely.minimum_rotated_rectangle(p).area else p, d, join_style="mitre")
        js = [j for j in T.query(y) if j != i]
        cut = [shapely.buffer(P[j], min(1.0 + (1.6 if j < i else 0.0), 3), join_style="mitre", quad_segs=1) for j in js] + list(RB[RT.query(y)])
        if cut: y = y.difference(shapely.union_all(cut))
        if hasattr(y, "geoms"): y = max(y.geoms, key=lambda g: g.intersection(p).area) if len(y.geoms) else p
        if y.is_empty or y.geom_type != "Polygon": continue
        y = shapely.simplify(y.buffer(-0.25, join_style="mitre").buffer(0.25, join_style="mitre"), 0.5)
        if y.is_empty or y.geom_type != "Polygon" or y.area < ar * 1.28 or not y.buffer(0.2).contains(p.buffer(-0.5)): continue
        q = shapely.get_coordinates(orient(y, -1).exterior)[:-1]
        if not 4 <= len(q) <= 24: continue
        e0 = r[1] - r[0]; n0 = np.array([-e0[1], e0[0]]) / max(np.hypot(*e0), 0.1); e = np.roll(q, -1, 0) - q; l = np.hypot(*e.T); nn = np.c_[-e[:, 1], e[:, 0]] / np.maximum(l, 0.1)[:, None]; mid = (q + np.roll(q, -1, 0)) / 2 - r.mean(0)
        sc = (nn @ n0) * np.minimum(l, 6) + 0.15 * (mid @ n0); sc[l < 2.6] = -99; g = int(sc.argmax())
        if l[g] < 2.6: continue
        q = np.roll(q, -g, 0); keep = p.buffer(0.35, join_style="mitre"); ring = shapely.LineString(np.vstack([q, q[:1]])); runs = [(q, 0, 0)]
        if ring.intersects(keep):                                     # the house stands at the edge of its plot: the wall stops there
            left = shapely.line_merge(ring.difference(keep)); gm = shapely.Point((q[0] + q[1]) / 2); runs = []
            for s in (left.geoms if hasattr(left, "geoms") else [left]):
                w = shapely.get_coordinates(s.simplify(0.2))
                if s.length < 1.2 or len(w) > 24: continue
                gate = next((a for a in range(len(w) - 1) if np.hypot(*(w[a + 1] - w[a])) >= 2.6 and shapely.LineString(w[a:a + 2]).distance(gm) < 0.3), 255); runs.append((w, gate, 1))
        st = 1 if k == 2 or u[2] < 0.22 else 2 if u[2] > 0.93 else 0; out.append((float(r[:, 0].mean()), float(r[:, 1].mean()), st, int((13 + 6 * rng.random()) if k != 4 else 20), int(bid) & 255, runs))
    return out
D = None
def load():
    R = records(); P = np.array([shapely.make_valid(shapely.Polygon(r[4])) for r in R]); L = [l for l in pickle.load(open(RAW + "/lines.pkl", "rb")) if l["kind"] <= 8 or l["kind"] == 10 or l["kind"] in (12, 13)]
    RB = shapely.buffer(np.array([shapely.LineString(l["p"]) for l in L]), np.array([l["w"] / 2 + 0.9 for l in L]), cap_style="flat"); return R, P, STRtree(P), RB, STRtree(RB)
if __name__ == "__main__":
    t0 = time.time(); N = len(records()); W, Dp = TX1 - TX0, TZ1 - TZ0; cells = collections.defaultdict(list); c = 0; styles = collections.Counter(); step = 2600
    with ProcessPoolExecutor(8) as ex:
        for res in ex.map(job, [(i, min(i + step, N)) for i in range(0, N, step)]):
            for x, z, st, h, s, runs in res:
                tx, tz = int(x // TILE), int(z // TILE)
                for q, gate, op in runs: cells[tx, tz].append(struct.pack("<BBBBBB", len(q), st, h, s, gate, op) + np.clip(np.round((q - (tx * TILE, tz * TILE)) * 16), -32000, 32000).astype(np.int16).tobytes())
                c += 1; styles[st] += 1
    ix = np.zeros(W * Dp + 1, np.uint32); body = bytearray()
    for i in range(W * Dp):
        ix[i] = len(body)
        for r in cells.get((i % W + TX0, i // W + TZ0), []): body += r
    ix[-1] = len(body); raw = ix.tobytes() + bytes(body); open(OUT + "/walls.bin", "wb").write(zlib.compress(raw, 9)); json.dump(len(raw), open(RAW + "/walls_size.json", "w")); print("plots with walls", c, dict(styles), "of", N, "| %.1f MB, %.0f s" % (os.path.getsize(OUT + "/walls.bin") / 1e6, time.time() - t0))
