"""Which way the field plots lie, per 512 m block (0-89 degrees, from the streets around them), and roofs / roads as class 9 in cls.bin."""
import json, pickle, zlib
from common import *
from PIL import Image
L = pickle.load(open(RAW + "/lines.pkl", "rb")); B = 512; bw, bd = (X1 - X0) // B, (Z1 - Z0) // B; hist = np.zeros((bd, bw, 90))
for l in L:
    if l["kind"] > 6: continue
    p = np.asarray(l["p"], float); e = np.diff(p, axis=0); n = np.hypot(*e.T); m = (p[1:] + p[:-1]) / 2; a = np.degrees(np.arctan2(e[:, 1], e[:, 0])) % 90
    np.add.at(hist, (np.clip((m[:, 1] - Z0) // B, 0, bd - 1).astype(int), np.clip((m[:, 0] - X0) // B, 0, bw - 1).astype(int), a.astype(int) % 90), n)
h = np.pad(hist, ((2, 2), (2, 2), (0, 0))); s = sum(h[2 + j:h.shape[0] - 2 + j, 2 + i:h.shape[1] - 2 + i] * (1.0 if i == j == 0 else 0.35 if max(abs(i), abs(j)) == 1 else 0.05) for i in range(-2, 3) for j in range(-2, 3))
k = np.exp(-0.5 * (np.arange(-9, 10) / 3) ** 2); s = sum(np.roll(s, i, 2) * w for i, w in zip(range(-9, 10), k)); dirs = s.argmax(2); dirs[s.max(2) < 1] = 80
m = json.load(open(OUT + "/twin.json")); m["dirs"] = dirs.ravel().tolist(); m["dw"] = bw
c = np.load(RAW + "/use4.npy"); H4, W4 = c.shape; b = np.load(RAW + "/built2.npy").reshape(H4, 2, W4, 2).mean(axis=(1, 3)); c = c.copy(); c[(b > 0.3) & (c != 6) & (c != 5)] = 9
raw = c.tobytes(); open(OUT + "/cls.bin", "wb").write(zlib.compress(raw, 9)); m["size"]["cls"] = len(raw); json.dump(m, open(OUT + "/twin.json", "w"))
a = np.asarray(Image.open(OUT + "/sat.png").convert("RGB")).astype(np.float32) / 255; a = np.where(a <= 0.04045, a / 12.92, ((a + 0.055) / 1.055) ** 2.4); cc = c[::2, ::2][:a.shape[0], :a.shape[1]] == 2; t = a.sum(2) + 1e-4
g = (a[..., 1] - 0.5 * (a[..., 0] + a[..., 2])) / t; r = (a[..., 0] - a[..., 1]) / t; print("directions", np.bincount(dirs.ravel() // 10), "\ngreen index", np.percentile(g[cc], [10, 25, 40, 55, 70, 85, 95]).round(3), "\nred index", np.percentile(r[cc], [10, 25, 40, 55, 70, 85, 95]).round(3), "\nbrightness", np.percentile(t[cc] / 3, [10, 25, 50, 75, 90]).round(3))
