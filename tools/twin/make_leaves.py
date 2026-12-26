"""Leaf cluster pictures for the tree crowns (own drawing, no source images) -> assets/generated/leaves.png
Four 512 px squares: broad leaves (sal, shisham), mango, poplar / eucalyptus, chir pine needles."""
import math, os, random
import numpy as np
from PIL import Image, ImageDraw, ImageFilter
S, K = 512, 2; random.seed(4)
def leaf(d, x, y, a, l, w, col):
    c, s = math.cos(a), math.sin(a); n = 9; up, dn = [], []
    for i in range(n + 1):
        t = i / n; r = w * math.sin(math.pi * t ** 0.8) * (1 - 0.25 * t); px, py = x + c * l * t, y + s * l * t
        up.append((px - s * r, py + c * r)); dn.append((px + s * r, py - c * r))
    d.polygon(up + dn[::-1], fill=col); m = tuple(min(255, int(v * 1.25)) for v in col[:3]) + (255,)
    d.line([(x, y), (x + c * l * .95, y + s * l * .95)], fill=m, width=max(1, int(w / 5)))
def cluster(kind):
    im = Image.new("RGBA", (S * K, S * K)); d = ImageDraw.Draw(im); C = S * K / 2
    for layer in range(3):
        sh = 0.55 + 0.22 * layer
        for _ in range((130, 120, 150, 42)[kind]):
            r = C * 0.80 * math.sqrt(random.random()); t = random.random() * math.tau; x, y = C + r * math.cos(t), C + r * math.sin(t) * 0.92; b = random.uniform(0.8, 1.2) * sh
            if kind == 0: leaf(d, x, y, t + random.uniform(-1, 1), random.uniform(62, 100), random.uniform(20, 30), (int(82 * b), int(112 * b), int(38 * b), 255))
            elif kind == 1: leaf(d, x, y, math.pi / 2 + random.uniform(-1.0, 1.0), random.uniform(95, 150), random.uniform(13, 19), (int(52 * b), int(86 * b), int(32 * b), 255))
            elif kind == 2: leaf(d, x, y, math.pi / 2 + random.uniform(-1.3, 1.3), random.uniform(50, 85), random.uniform(13, 22), (int(98 * b), int(124 * b), int(58 * b), 255))
            else:
                for _ in range(26):
                    a = random.random() * math.tau; l = random.uniform(80, 150); d.line([(x, y), (x + l * math.cos(a), y + l * math.sin(a) * 0.9 + 14)], fill=(int(74 * b), int(104 * b), int(48 * b), 255), width=5)
    im = im.resize((S, S), Image.LANCZOS); a = np.asarray(im).astype(np.float32); al = a[..., 3:] / 255; rgb = a[..., :3]
    fill = np.asarray(Image.fromarray((np.concatenate([rgb * al, al * 255], 2)).astype(np.uint8), "RGBA").filter(ImageFilter.GaussianBlur(24))).astype(np.float32); f = fill[..., :3] / np.maximum(fill[..., 3:] / 255, 0.02)
    out = np.where(al > 0.5, rgb, np.clip(f, 0, 255)); return np.concatenate([out, al * 255], 2).astype(np.uint8)
im = np.concatenate([cluster(k) for k in range(4)], 1); Image.fromarray(im, "RGBA").save(os.path.join(os.path.dirname(__file__), "..", "..", "assets", "generated", "leaves.png")); print(im.shape, "covered", [(im[:, i * S:(i + 1) * S, 3] > 127).mean().round(2) for i in range(4)])
