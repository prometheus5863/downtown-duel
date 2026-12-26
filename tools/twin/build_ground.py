"""Land heights (16 m), horizon (128 m), satellite colour and ground classes (4 m) -> data/twin.  Needs lines.pkl, buildings.pkl, chm.u8, sat8.npy."""
import json, pickle, sys, zlib
sys.path.insert(0, os.path.dirname(__file__)) if (os := __import__("os")) else None
from common import *
from numpy.lib.stride_tricks import sliding_window_view as win
from PIL import Image
import importlib.util
spec = importlib.util.spec_from_file_location("mk", os.path.join(os.path.dirname(__file__), "..", "geo", "make_haldwani.py")); mk = importlib.util.module_from_spec(spec); spec.loader.exec_module(mk)
def box(a, r):                                               # mean over (2r+1) squared
    p = np.pad(a, r + 1, mode="edge").cumsum(0).cumsum(1); n = 2 * r + 1
    return ((p[n:, n:] - p[:-n, n:] - p[n:, :-n] + p[:-n, :-n]) / n ** 2)[:a.shape[0], :a.shape[1]]
def blur(a, r, k=3):
    for _ in range(k): a = box(a.astype(np.float64), r)
    return a
dem = mk.read_dem(RAW + "/dem/dem.tif")
def sample(x, z):
    lon, lat = to_lonlat(x, z); r = np.clip((30 - lat) * 3600 - 0.0, 0, dem.shape[0] - 2.001); c = np.clip((lon - 79) * 3600, 0, dem.shape[1] - 2.001)
    i, j = r.astype(int), c.astype(int); a, b = r - i, c - j
    return (dem[i, j] * (1 - a) + dem[i + 1, j] * a) * (1 - b) + (dem[i, j + 1] * (1 - a) + dem[i + 1, j + 1] * a) * b
def grid(x0, z0, w, d, s): return np.meshgrid(x0 + np.arange(w) * s, z0 + np.arange(d) * s)
G = 16; gx0, gz0 = X0 - 32, Z0 - 32; W, D = (X1 - X0) // G + 5, (Z1 - Z0) // G + 5
x, z = grid(gx0, gz0, W, D, G); raw = sample(x, z)
# how much of each 16 m cell is under trees, and how tall; how much is built
chm = np.memmap(RAW + "/trees/chm.u8", np.uint8, "r", shape=(Z1 - Z0, X1 - X0))
cell = chm[:(Z1 - Z0) // G * G, :(X1 - X0) // G * G].reshape((Z1 - Z0) // G, G, (X1 - X0) // G, G)
th = np.zeros((D, W)); cov = np.zeros((D, W)); th[2:-3, 2:-3] = cell.mean(axis=(1, 3)) / 5; cov[2:-3, 2:-3] = (cell > 15).mean(axis=(1, 3))
base = blur(raw, 6); gy, gx = np.gradient(base, G); steep = np.clip((blur(np.hypot(gx, gy), 4) - 0.05) / 0.10, 0, 1)
low = np.percentile(win(np.pad(raw, 3, mode="edge"), (7, 7)).reshape(D, W, 49), 22, axis=2)          # plains: roofs and crowns stick out, the ground is what lies low
flat = blur(low, 2)
hill = blur(raw - blur(th, 1, 1) * 0.55, 1, 2)
h = flat * (1 - steep) + hill * steep
h = np.round(h * 32) / 32
print("ground", W, D, "lowest %.0f highest %.0f m" % (h.min(), h.max()), "| taken off in the plains, mean %.1f m" % float((raw - h)[steep < 0.1].mean()))
FG = 128; fx0, fz0, FW, FD = -45056, -61440, 705, 673
fx, fz = grid(fx0, fz0, FW, FD, FG); far = blur(sample(fx, fz), 1, 1); print("horizon up to %.0f m" % far.max())
size = {}
def put(n, a): b = a.tobytes(); size[n] = len(b); open("%s/%s.bin" % (OUT, n), "wb").write(zlib.compress(b, 9))
put("ground", h.astype("<f4")); put("far", far.astype("<f4")); np.save(RAW + "/ground16.npy", h.astype(np.float32)); np.save(RAW + "/steep16.npy", steep.astype(np.float32))
sat = np.load(RAW + "/satellite/sat8.npy"); Image.fromarray(sat.transpose(1, 2, 0)).save(OUT + "/sat.png")
meta = OUT + "/twin.json"; m = json.load(open(meta)); m["size"].update(size)
m.update(w=W, d=D, step=G, x0=gx0, z0=gz0, area=[X0, Z0, X1 - X0, Z1 - Z0], far=dict(w=FW, d=FD, step=FG, x0=fx0, z0=fz0)); json.dump(m, open(meta, "w"))
