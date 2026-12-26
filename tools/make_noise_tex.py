"""Bakes the tileable procedural noise the shaders use into assets/generated/ (numpy + Pillow).
   detail.png : RG = normal of fine fbm noise, B = fine height, A = coarse fbm (patches, puddles, clouds)
   cobble.png : RG = normal of rounded stones,  B = stone height (0 = joint), A = random value per stone
   Run: python tools/make_noise_tex.py ."""
import os, sys
import numpy as np
from PIL import Image
P = sys.argv[1] if len(sys.argv) > 1 else "."
N = 512
rng = np.random.default_rng(11)


def perlin(cells):
    """Tileable gradient noise, N x N, `cells` lattice cells per side."""
    ang = rng.random((cells, cells)) * 2 * np.pi
    gx, gy = np.cos(ang), np.sin(ang)
    t = np.arange(N) * cells / N
    i = t.astype(int); f = t - i
    y0, x0 = np.meshgrid(i, i, indexing="ij"); fy, fx = np.meshgrid(f, f, indexing="ij")
    x1, y1 = (x0 + 1) % cells, (y0 + 1) % cells
    fade = lambda v: v * v * v * (v * (v * 6 - 15) + 10)
    u, v = fade(fx), fade(fy)
    dot = lambda yy, xx, dy, dx: gx[yy, xx] * dx + gy[yy, xx] * dy
    a = dot(y0, x0, fy, fx) * (1 - u) + dot(y0, x1, fy, fx - 1) * u
    b = dot(y1, x0, fy - 1, fx) * (1 - u) + dot(y1, x1, fy - 1, fx - 1) * u
    return a * (1 - v) + b * v


def fbm(cells, octaves, gain=0.55):
    out, amp = 0, 1.0
    for o in range(octaves):
        out = out + perlin(cells * 2 ** o) * amp
        amp *= gain
    return (out - out.min()) / (out.max() - out.min())


def normal(h, strength):
    dx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) * strength
    dy = (np.roll(h, -1, 0) - np.roll(h, 1, 0)) * strength
    n = np.sqrt(dx * dx + dy * dy + 1)
    return -dx / n * 0.5 + 0.5, -dy / n * 0.5 + 0.5


def save(name, *ch):
    img = np.stack([np.clip(c * 255 + 0.5, 0, 255).astype(np.uint8) for c in ch], -1)
    Image.fromarray(img, "RGBA").save(os.path.join(P, "assets/generated", name), optimize=True)


fine = fbm(16, 5, 0.7)
save("detail.png", *normal(fine, 9.0), fine, fbm(4, 5))

# stones: jittered grid Voronoi (tileable), height from the distance to the nearest joint
C = 9
pts = (np.stack(np.meshgrid(np.arange(C), np.arange(C), indexing="ij"), -1) + 0.5 + rng.uniform(-0.33, 0.33, (C, C, 2)))
ids = rng.random((C, C))
yy, xx = np.meshgrid(np.arange(N) * C / N, np.arange(N) * C / N, indexing="ij")
f1 = np.full((N, N), 9.0); f2 = f1.copy(); cid = np.zeros((N, N))
for dy in range(-1, 2):
    for dx in range(-1, 2):
        cy, cx = yy.astype(int) + dy, xx.astype(int) + dx
        p = pts[cy % C, cx % C]
        d = np.hypot(yy - (p[..., 0] + cy - cy % C), xx - (p[..., 1] + cx - cx % C))
        near = d < f1
        f2 = np.where(near, f1, np.minimum(f2, d)); cid = np.where(near, ids[cy % C, cx % C], cid); f1 = np.minimum(f1, d)
h = np.clip((f2 - f1) / 0.32, 0, 1) ** 0.5
save("cobble.png", *normal(h + fine * 0.10, 5.0), h, cid)
print("wrote assets/generated/detail.png, cobble.png")
