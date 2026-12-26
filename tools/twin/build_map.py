"""The map you open in the game: drawn from the same data, 4 m a pixel -> data/twin/map.png"""
import pickle, json, time
from common import *
import shapely
from PIL import Image, ImageDraw, ImageFilter
S = 4; W, H = (X1 - X0) // S, (Z1 - Z0) // S; t0 = time.time()
c = np.load(RAW + "/use4.npy"); pal = np.array([[238, 232, 218], [214, 226, 188], [236, 229, 190], [200, 219, 168], [178, 206, 160], [226, 222, 212], [160, 200, 222], [226, 220, 210], [212, 216, 180]], np.uint8); a = pal[c].astype(np.float32)
import zlib
m = json.load(open(OUT + "/twin.json")); g = np.frombuffer(zlib.decompress(open(OUT + "/ground.bin", "rb").read()), np.float32).reshape(m["d"], m["w"]); gz, gx = np.gradient(g, 16); sh = np.clip(1 + (gx * 0.7 + gz * 0.7) * 0.9, 0.72, 1.12)[2:-3, 2:-3]
sh = np.asarray(Image.fromarray((sh * 180).astype(np.uint8)).resize((W, H), Image.BICUBIC)).astype(np.float32) / 180; im = Image.fromarray(np.clip(a * sh[..., None], 0, 255).astype(np.uint8)); d = ImageDraw.Draw(im)
tp = lambda q: [((x - X0) / S, (z - Z0) / S) for x, z in q]
for p in pickle.load(open(RAW + "/final_buildings.pkl", "rb")): d.polygon(tp(shapely.get_coordinates(p.exterior)), fill=(203, 190, 176))
L = pickle.load(open(RAW + "/lines.pkl", "rb")); ST = {0: (7, (232, 146, 98)), 1: (6, (244, 190, 110)), 2: (5, (247, 214, 130)), 3: (4, (252, 236, 170)), 4: (3, (255, 255, 255)), 5: (2, (255, 255, 255)), 6: (1, (250, 250, 250)), 7: (1, (206, 188, 150)), 8: (1, (214, 200, 170))}
for l in L:
    if l["kind"] in (12, 13, 14): d.line(tp(l["p"]), fill=(130, 180, 210), width=2 if l["kind"] == 12 else 1)
for k in range(8, -1, -1):
    for l in L:
        if l["kind"] == k and k <= 3: d.line(tp(l["p"]), fill=(178, 140, 96), width=ST[k][0] + 2, joint="curve")
    for l in L:
        if l["kind"] == k: d.line(tp(l["p"]), fill=ST[k][1], width=ST[k][0], joint="curve")
for l in L:
    if l["kind"] == 10: d.line(tp(l["p"]), fill=(90, 90, 96), width=2)
im.save(OUT + "/map.png", optimize=False); print(im.size, "%.1f MB %.0f s" % (os.path.getsize(OUT + "/map.png") / 1e6, time.time() - t0)); im.crop((W // 2 - 100, H // 3 - 100, W // 2 + 1100, H // 3 + 700)).save(RAW + "/look_map.png")
