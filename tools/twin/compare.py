"""Game picture from straight above next to the satellite picture of the same ground, and how the colours differ at the satellite's 10 m.
python compare.py <game top view.png> <x> <z> <height above ground> <out.jpg>   (field of view 65 degrees, north up)"""
import json, sys, math
import numpy as np
from PIL import Image
from common import OUT
g = Image.open(sys.argv[1]).convert("RGB"); x, z, up = map(float, sys.argv[2:5])
m = json.load(open(OUT + "/twin.json")); a = m["area"]; sat = Image.open(OUT + "/sat.png").convert("RGB")
hz = up * math.tan(math.radians(32.5)); hx = hz * g.width / g.height
sx, sz = sat.width / a[2], sat.height / a[3]
box = ((x - hx - a[0]) * sx, (z - hz - a[1]) * sz, (x + hx - a[0]) * sx, (z + hz - a[1]) * sz)
s = sat.transform(g.size, Image.EXTENT, box, Image.BICUBIC)
pair = Image.new("RGB", (g.width, g.height * 2 + 6)); pair.paste(g, (0, 0)); pair.paste(s, (0, g.height + 6)); pair.save(sys.argv[5], quality=88)
cell = max(int(10 * g.width / (2 * hx)), 1); n = (g.width // cell, g.height // cell)
ga, sa = (np.asarray(i.resize(n, Image.BOX), float) for i in (g, s))
lum = lambda c: c @ [0.3, 0.59, 0.11]
print("mean colour  game", ga.mean((0, 1)).round(), " satellite", sa.mean((0, 1)).round(), " brightness match (correlation) %.2f" % np.corrcoef(lum(ga).ravel(), lum(sa).ravel())[0, 1])
# the same per kind of ground (classes of geo.gd; 9 = built-up)
import zlib
c = np.frombuffer(zlib.decompress(open(OUT + "/cls.bin", "rb").read()), np.uint8).reshape(int(m["cd"]), int(m["cw"]))
u = np.clip(((np.arange(n[0]) + 0.5) / n[0] * 2 - 1) * hx + x - a[0], 0, None) / 4; v = np.clip(((np.arange(n[1]) + 0.5) / n[1] * 2 - 1) * hz + z - a[1], 0, None) / 4
k = c[np.ix_(np.clip(v.astype(int), 0, c.shape[0] - 1), np.clip(u.astype(int), 0, c.shape[1] - 1))]
for i, name in enumerate("yard grass crop orchard forest gravel water paved scrub built".split()):
    if (k == i).mean() > 0.01: print("  %-8s %4.0f %%   game %s   satellite %s" % (name, 100 * (k == i).mean(), ga[k == i].mean(0).round(), sa[k == i].mean(0).round()))
