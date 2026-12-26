"""River stones for the ground of the real-size map -> assets/generated/stones.png (1024 px = 3.2 m, tileable)
R, G slope of the surface in x and z (0.5 = flat)   B a tone for each stone (0 = sand)   A height (1 = 10 cm)"""
import os
import numpy as np
from PIL import Image
N = 1024; M = 3.2 / N; rng = np.random.default_rng(11); HERE = os.path.dirname(os.path.abspath(__file__))
H = np.zeros((N, N)); T = np.zeros((N, N)); full = np.zeros((N, N), bool)
def lay(count, lo, hi, tries):
    n = 0
    for _ in range(tries):
        if n >= count: break
        r = lo * (hi / lo) ** (rng.random() ** 1.6) / M; cx, cy = rng.random(2) * N; k = int(r * 1.35) + 2
        ys, xs = np.arange(int(cy) - k, int(cy) + k + 1), np.arange(int(cx) - k, int(cx) + k + 1); X, Y = np.meshgrid(xs - cx, ys - cy)
        a = rng.random() * np.pi; u, v = X * np.cos(a) + Y * np.sin(a), (-X * np.sin(a) + Y * np.cos(a)) / rng.uniform(0.6, 0.95)
        w = np.arctan2(v, u); rad = r * (1 + 0.09 * np.sin(2 * w + rng.random() * 6) + 0.06 * np.sin(3 * w + rng.random() * 6) + 0.035 * np.sin(5 * w + rng.random() * 6)); d = np.hypot(u, v) / rad
        on = d < 1; ix = np.ix_(ys % N, xs % N)
        if (full[ix] & (d < 1.03)).sum() > on.sum() * 0.04: continue
        h = r * M * rng.uniform(0.55, 0.85) * np.clip(1 - d ** 2.6, 0, 1) ** 0.62 * (1 + 0.16 * (u / r) * rng.uniform(-1, 1))
        new = on & ~full[ix]; hh, tt, ff = H[ix], T[ix], full[ix]
        hh[new] = h[new]; tt[new] = rng.uniform(0.12, 1.0); ff[new] = True; H[ix], T[ix], full[ix] = hh, tt, ff; n += 1
    return n
print([lay(16, 0.085, 0.15, 400), lay(150, 0.035, 0.085, 2500), lay(1300, 0.014, 0.035, 9000), lay(5200, 0.006, 0.014, 16000)], "stones, cover %.2f" % full.mean())
f = np.hypot(*np.meshgrid(np.fft.fftfreq(N) * N, np.fft.fftfreq(N) * N, indexing="ij")); f[0, 0] = 1
def noise(lo, hi): v = np.fft.ifft2(np.fft.fft2(rng.standard_normal((N, N))) * f ** -1.0 * np.exp(-(lo / f) ** 4) * np.exp(-(f / hi) ** 4)).real; return v / v.std()
H2 = H + noise(30, 300) * np.where(full, 0.0005, 0.0009)
gx, gy = (np.roll(H2, -1, 1) - np.roll(H2, 1, 1)) / (2 * M), (np.roll(H2, -1, 0) - np.roll(H2, 1, 0)) / (2 * M)
im = np.stack([np.clip(0.5 - gx * 0.30, 0, 1), np.clip(0.5 - gy * 0.30, 0, 1), T, np.clip(H / 0.10, 0, 1)], -1)
Image.fromarray((im * 255 + 0.5).astype(np.uint8)).save(HERE + "/../../assets/generated/stones.png", optimize=True)
