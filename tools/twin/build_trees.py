"""Single trees from the 1 m tree-height map -> data/twin/trees.bin: per 256 m tile, 4 bytes a tree: x, z (metres), height (0.2 m), kind.
Kinds: 0 broadleaf (sal, shisham, town trees), 1 orchard (mango, litchi), 2 tall and narrow (poplar, eucalyptus), 3 pine on the hills, 4 shrub."""
import json, pickle, time, zlib, sys
from concurrent.futures import ProcessPoolExecutor
from common import *
from numpy.lib.stride_tricks import sliding_window_view as win
H, W = Z1 - Z0, X1 - X0
def strip(tz):
    chm = np.memmap(RAW + "/trees/chm.u8", np.uint8, "r", shape=(H, W)); bld = np.load(RAW + "/built2.npy", mmap_mode="r"); g = np.load(RAW + "/ground16.npy", mmap_mode="r"); st = np.load(RAW + "/steep16.npy", mmap_mode="r"); use = np.load(RAW + "/use4.npy", mmap_mode="r")
    r0 = tz * TILE; P = 8; a = np.zeros((TILE + 2 * P, W + 2 * P), np.uint8); lo, hi = max(r0 - P, 0), min(r0 + TILE + P, H); a[lo - r0 + P:hi - r0 + P, P:-P] = chm[lo:hi]
    b = np.repeat(np.repeat(np.asarray(bld[r0 // 2:(r0 + TILE) // 2]), 2, 0), 2, 1) > 0
    s = a.astype(np.float32); s = (np.pad(s, 1)[:-2, 1:-1] + np.pad(s, 1)[2:, 1:-1] + np.pad(s, 1)[1:-1, :-2] + np.pad(s, 1)[1:-1, 2:] + 2 * s) / 6
    rng = np.random.default_rng(tz + 7); s += rng.random(s.shape) * 0.4
    m3 = win(np.pad(s, 2), (5, 5)).max(axis=(2, 3)); core = s[P:-P, P:-P]; top = (core >= m3[P:-P, P:-P] - 1e-3) & (core > 12) & ~b      # highest within 2 m
    m7 = win(np.pad(s, 4), (9, 9))[::1, ::1]
    big = core > 30; idx = np.argwhere(top); out = []
    hh = core[idx[:, 0], idx[:, 1]]; keep = np.ones(len(idx), bool)
    far = np.array([core[max(i - 4, 0):i + 5, max(j - 4, 0):j + 5].max() for i, j in idx]) if len(idx) else np.zeros(0)
    keep = (hh >= far - 1e-3) | (hh < 30); idx, hh = idx[keep], hh[keep]                                                                  # tall crowns stand further apart
    res = [b""] * (W // TILE)
    if len(idx):
        x, z = idx[:, 1], idx[:, 0]; stp = st[(r0 + z) // 16 + 2, x // 16 + 2]; alt = g[(r0 + z) // 16 + 2, x // 16 + 2]; u = use[(r0 + z) // 4, x // 4]; r = rng.random(len(x))
        k = np.zeros(len(x), int); k[u == 3] = 1; k[(u == 2) & (hh > 45) & (r < 0.6)] = 2; k[(alt > 1050) & (stp > 0.4) & (r < 0.75)] = 3; k[hh < 16] = 4
        t = x // TILE; o = np.argsort(t, kind="stable"); rec = np.c_[x % TILE, z % TILE, np.minimum(hh, 250), k].astype(np.uint8)[o]; c = np.bincount(t, minlength=W // TILE); e = np.r_[0, np.cumsum(c)]
        res = [rec[e[i]:e[i + 1]].tobytes() for i in range(len(c))]
    return res
if __name__ == "__main__":
    t0 = time.time()
    with ProcessPoolExecutor(10) as ex: rows = list(ex.map(strip, range(H // TILE)))
    cells = [c for r in rows for c in r]; index = np.r_[0, np.cumsum([len(c) for c in cells])].astype(np.uint32); raw = index.tobytes() + b"".join(cells)
    open(OUT + "/trees.bin", "wb").write(zlib.compress(raw, 9)); m = json.load(open(OUT + "/twin.json")); m["size"]["trees"] = len(raw); json.dump(m, open(OUT + "/twin.json", "w"))
    k = np.frombuffer(b"".join(cells), np.uint8).reshape(-1, 4); print("trees", len(k), "kinds", np.bincount(k[:, 3]), "median height %.1f m, tallest %.1f" % (np.median(k[:, 2]) / 5, k[:, 2].max() / 5), "busiest tile", max(len(c) for c in cells) // 4, "| %.1f MB, %.0f s" % (os.path.getsize(OUT + "/trees.bin") / 1e6, time.time() - t0))
