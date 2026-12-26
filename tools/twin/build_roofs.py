"""The colour of every roof from the satellite picture (Sentinel-2, 10 m) -> data/twin/roofs.bin: 2 bytes per building id (r5 g6 b5)
A 10 m pixel mixes a small roof with what lies around it: strong reds and blues (painted tin, tiles) are kept, greens (the trees next door)
are taken out, and the brightness is stretched away from that of the neighbourhood."""
import json, struct, zlib
import numpy as np
from PIL import Image
from common import *
m = json.load(open(OUT + "/twin.json")); a = m["area"]; sat = np.asarray(Image.open(OUT + "/sat.png").convert("RGB"), float); H, W = sat.shape[:2]
d = zlib.decompress(open(OUT + "/buildings.bin", "rb").read()); n = m["tw"] * m["td"]; index = np.frombuffer(d[:4 * (n + 1)], np.uint32); ids, X, Z, big = [], [], [], []
for t in range(n):
    at, end = 4 * (n + 1) + int(index[t]), 4 * (n + 1) + int(index[t + 1]); ox, oz = (t % m["tw"] + m["tx0"]) * 256, (t // m["tw"] + m["tz0"]) * 256
    while at < end:
        c, i = d[at + 2], struct.unpack_from("<I", d, at + 8)[0]; q = np.frombuffer(d, np.int16, c * 2, at + 12).reshape(-1, 2) / 16.0; at += 12 + 4 * c
        x, z = q[:, 0], q[:, 1]; area = abs(np.dot(x, np.roll(z, -1)) - np.dot(z, np.roll(x, -1))) / 2; ids.append(i); X.append(ox + x.mean()); Z.append(oz + z.mean()); big.append(area)
ids, X, Z, big = map(np.array, (ids, X, Z, big))
def pick(im, x, z):
    u, v = (x - a[0]) / a[2] * W - 0.5, (z - a[1]) / a[3] * H - 0.5; i, j = np.clip(u.astype(int), 0, W - 2), np.clip(v.astype(int), 0, H - 2); fu, fv = np.clip(u - i, 0, 1)[:, None], np.clip(v - j, 0, 1)[:, None]
    return im[j, i] * (1 - fu) * (1 - fv) + im[j, i + 1] * fu * (1 - fv) + im[j + 1, i] * (1 - fu) * fv + im[j + 1, i + 1] * fu * fv
c = pick(sat, X, Z); lum = c @ [0.3, 0.59, 0.11]
around = np.asarray(Image.fromarray((sat @ [0.3, 0.59, 0.11]).astype(np.uint8)).resize((W // 8, H // 8), Image.BOX).resize((W, H), Image.BICUBIC), float); base = pick(around[..., None], X, Z)[:, 0]
L = np.clip(lum + (lum - base) * 0.55 + 14, 62, 232); L = 98 + (L - 62) * 0.72                   # no roof is as dark as a pixel with trees and shade in it
hue = c - lum[:, None]; red = np.clip((c[:, 0] - np.maximum(c[:, 1], c[:, 2]) - 14) / 30, 0, 1); blue = np.clip((c[:, 2] - c[:, 0] - 8) / 26, 0, 1)
grey = np.stack([L * 1.02, L * 0.985, L * 0.93], -1)                             # weathered concrete
tin = L[:, None] + hue * 1.5; k = np.maximum(red, blue)[:, None]; out = np.clip(grey * (1 - k) + tin * k + hue * 0.25 * (1 - k) * (c[:, 1:2] < np.maximum(c[:, 0:1], c[:, 2:3])), 30, 245)
r = np.zeros(ids.max() + 1, np.uint16); q = (out / 255 * [31, 63, 31] + 0.5).astype(int); r[ids] = q[:, 0] << 11 | q[:, 1] << 5 | q[:, 2]
raw = r.tobytes(); open(OUT + "/roofs.bin", "wb").write(zlib.compress(raw, 9)); m["size"]["roofs"] = len(raw); json.dump(m, open(OUT + "/twin.json", "w"))
print(len(ids), "roofs; red", int((red > .5).sum()), "blue", int((blue > .5).sum()), "white (over 200)", int((L > 200).sum()), "; brightness percentiles", np.percentile(L, [5, 25, 50, 75, 95]).round(), os.path.getsize(OUT + "/roofs.bin") // 1024, "KB")
