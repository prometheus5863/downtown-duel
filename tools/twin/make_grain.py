"""Tileable surface noise for the real-size map -> assets/generated/grain.png (1024 px, no direction in it, unlike detail.png)
R fine grain (plaster, asphalt, soil)   G soft clouds (stains, tone)   B cracks (bright = crack, rare)   A pebbles, a brightness for each"""
import sys, os
import numpy as np
from PIL import Image
N = 1024; rng = np.random.default_rng(5); HERE = os.path.dirname(os.path.abspath(__file__))
fy, fx = np.meshgrid(np.fft.fftfreq(N) * N, np.fft.fftfreq(N) * N, indexing="ij"); f = np.hypot(fx, fy); f[0, 0] = 1
def noise(lo, hi, power, std):
    a = f ** -power * np.exp(-(lo / f) ** 4) * np.exp(-(f / hi) ** 4); a[0, 0] = 0
    v = np.fft.ifft2(np.fft.fft2(rng.standard_normal((N, N))) * a).real
    return np.clip(0.5 + v / v.std() * std, 0, 1)
def cells(n):
    """distance to the nearest and second nearest point of a jittered n x n grid, and which cell it was"""
    p = rng.random((n, n, 2)) * 0.9 + 0.05; y, x = np.meshgrid(np.arange(N) * n / N, np.arange(N) * n / N, indexing="ij"); iy, ix = y.astype(int), x.astype(int)
    d1, d2, who = np.full((N, N), 9.0), np.full((N, N), 9.0), np.zeros((N, N), int)
    for j in (-2, -1, 0, 1, 2):
        for i in (-2, -1, 0, 1, 2):
            cy, cx = (iy + j) % n, (ix + i) % n; q = p[cy, cx]; d = np.hypot(iy + j + q[..., 0] - y, ix + i + q[..., 1] - x); c = cy * n + cx
            near = d < d1; d2 = np.where(near, d1, np.minimum(d2, d)); who = np.where(near, c, who); d1 = np.where(near, d, d1)
    return d1, d2, who
R = noise(26, 420, 0.75, 0.20)
G = noise(2, 90, 1.55, 0.20)
wy, wx = noise(5, 40, 1.6, 0.2) - 0.5, noise(5, 40, 1.6, 0.2) - 0.5                   # bend the cracks
d1, d2, _ = cells(9); Y, X = np.meshgrid(np.arange(N), np.arange(N), indexing="ij")
edge = (d2 - d1)[(Y + wy * 26).astype(int) % N, (X + wx * 26).astype(int) % N]; strong = noise(3, 14, 1.0, 0.24)
B = np.clip(1 - edge / 0.035, 0, 1) * np.clip((strong - 0.42) * 5, 0, 1) * (0.7 + 0.6 * (R - 0.2))
d1, d2, who = cells(56); tone = rng.random(56 * 56)
A = np.clip((d2 - d1) * 2.2, 0, 1) ** 0.6 * (0.45 + 0.55 * tone[who])
im = np.stack([R, G, np.clip(B, 0, 1), A], -1); print("mean", im.mean((0, 1)).round(3), "std", im.std((0, 1)).round(3))
Image.fromarray((im * 255 + 0.5).astype(np.uint8)).save(HERE + "/../../assets/generated/grain.png", optimize=True)
