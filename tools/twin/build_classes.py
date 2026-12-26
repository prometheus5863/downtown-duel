"""What covers the ground, 4 m grid -> data/twin/cls.bin (classes as in geo.gd), and a 2 m mask of roofs and roads for the tree builder."""
import json, pickle, sys, time, zlib
from common import *
import shapely, rasterio.features as rf
from rasterio.transform import from_origin
from PIL import Image
YARD, GRASS, CROP, ORCHARD, FOREST, GRAVEL, WATER, PAVED, SCRUB = range(9)
H4, W4 = (Z1 - Z0) // 4, (X1 - X0) // 4; T4 = rasterio_t = from_origin(X0, -Z0, 4, 4); t0 = time.time()
def flip(g): return shapely.transform(g, lambda c: c * [1, -1])
def burn(shapes, s=4, all_touched=False):
    shapes = [flip(g) for g in shapes if not g.is_empty]
    if not shapes: return np.zeros(((Z1 - Z0) // s, (X1 - X0) // s), bool)
    return rf.rasterize(shapes, ((Z1 - Z0) // s, (X1 - X0) // s), transform=from_origin(X0, -Z0, s, s), all_touched=all_touched).astype(bool)
P = pickle.load(open(RAW + "/final_buildings.pkl", "rb")); lines = pickle.load(open(RAW + "/lines.pkl", "rb"))
roads = [shapely.LineString(l["p"]).buffer(l["w"] / 2 + 0.8, cap_style="flat") for l in lines if l["kind"] <= 7 or l["kind"] == 10]
if not os.path.exists(RAW + "/built2.npy") or "--all" in sys.argv: np.save(RAW + "/built2.npy", (burn(list(P), 2) | burn(roads, 2)).astype(np.uint8))
print("roofs and roads %.0f s" % (time.time() - t0), flush=True)
els = json.load(open(RAW + "/osm/area.json", encoding="utf8"))["elements"]; A = {}
KEYS = {("landuse", "farmland"): "crop", ("landuse", "orchard"): "orchard", ("landuse", "plant_nursery"): "orchard", ("landuse", "forest"): "forest", ("natural", "wood"): "forest", ("natural", "scrub"): "scrub", ("natural", "water"): "water",
        ("landuse", "grass"): "grass", ("leisure", "park"): "grass", ("leisure", "pitch"): "grass", ("leisure", "garden"): "grass", ("leisure", "stadium"): "grass", ("landuse", "industrial"): "yard", ("amenity", "parking"): "paved", ("landuse", "quarry"): "gravel", ("landuse", "residential"): "town"}
for e in els:
    n = next((v for (k, w), v in KEYS.items() if e.get("tags", {}).get(k) == w), None)
    if not n: continue
    rings = [e["geometry"]] if "geometry" in e else [m["geometry"] for m in e.get("members", []) if m.get("role") == "outer" and "geometry" in m]
    for r in rings:
        r = [p for p in r if p]
        if len(r) > 3:
            g = shapely.make_valid(shapely.Polygon(np.c_[to_world([p["lon"] for p in r], [p["lat"] for p in r])]))
            if g.geom_type in ("Polygon", "MultiPolygon"): A.setdefault(n, []).append(g)
print({k: len(v) for k, v in A.items()})
sat = np.load(RAW + "/satellite/sat8.npy").astype(np.float32); R, Gc, B = [np.repeat(np.repeat(c, 2, 0), 2, 1) for c in sat]
chm = np.memmap(RAW + "/trees/chm.u8", np.uint8, "r", shape=(Z1 - Z0, X1 - X0)); tree = np.concatenate([(chm[r:r + 1024].reshape(-1, 4, W4, 4) > 15).mean(axis=(1, 3)) for r in range(0, Z1 - Z0, 1024)])
def box(a, r):
    p = np.pad(a.astype(np.float64), r + 1, mode="edge").cumsum(0).cumsum(1); n = 2 * r + 1; return ((p[n:, n:] - p[:-n, n:] - p[n:, :-n] + p[:-n, :-n]) / n ** 2)[:a.shape[0], :a.shape[1]]
built = np.load(RAW + "/built2.npy").reshape(H4, 2, W4, 2).mean(axis=(1, 3)); near = box(built, 8); wood = box(tree, 6)
st = np.repeat(np.repeat(np.load(RAW + "/steep16.npy")[2:-3, 2:-3], 4, 0), 4, 1); bright = (R + Gc + B) / 3; green = Gc - (R + B) / 2
c = np.full((H4, W4), CROP, np.uint8)                                        # open plains here are fields unless something says otherwise
c[(near > 0.10)] = GRASS; c[(near > 0.17) & (green < 14)] = YARD
o = {k: burn(v) for k, v in A.items()}
z = lambda k: o.get(k, np.zeros((H4, W4), bool))
c[z("grass")] = GRASS; c[z("scrub")] = SCRUB; c[z("orchard") & (near < 0.2)] = ORCHARD
c[(st > 0.4) & (near < 0.1)] = SCRUB; c[(wood > 0.5) & (near < 0.12) & ~z("orchard")] = FOREST; c[z("forest") & (wood > 0.15) & (near < 0.12)] = FOREST
c[(wood > 0.28) & (c == CROP)] = ORCHARD
river = [l for l in lines if l["kind"] == 12]
whit = box((bright > 78) & (green < 14), 2) > 0.5                              # washed stones shine in the satellite picture
bed = burn([shapely.LineString(l["p"]).buffer(330 if l["name"] else 45) for l in river]) & whit & (near < 0.05) & (wood < 0.3)
c[z("gravel") & (wood < .3)] = GRAVEL; c[z("yard") & (wood < 0.3)] = YARD; c[z("paved")] = PAVED; c[z("water")] = WATER; c[bed | z("water") & whit] = GRAVEL
# open ground between houses that is too small to farm (under 1.2 ha): grass if it is green, else bare. Bigger gaps in the outskirts really are fields
small = (c == CROP) & (rf.sieve((c == CROP).astype(np.uint8), 750, connectivity=4) == 0) & (box(built, 40) > 0.06)
c[small] = np.where(green[small] < 14, YARD, GRASS); print("too small for a field: %.0f ha" % (small.sum() * 16 / 1e4))
print("inside the mapped rivers: brightness", np.percentile(bright[z("water")], [10, 30, 50, 70, 90]).round())

np.save(RAW + "/use4.npy", c); b = c.tobytes(); open(OUT + "/cls.bin", "wb").write(zlib.compress(b, 9)); m = json.load(open(OUT + "/twin.json")); m["size"]["cls"] = len(b); m.update(cw=W4, cd=H4); json.dump(m, open(OUT + "/twin.json", "w"))
n = ["yard", "grass", "crop", "orchard", "forest", "gravel", "water", "paved", "scrub"]; print({k: "%.1f%%" % (100 * float((c == i).mean())) for i, k in enumerate(n)}, "%.0f s" % (time.time() - t0))
pal = np.array([[196, 170, 130], [150, 180, 90], [200, 200, 90], [90, 150, 60], [30, 90, 40], [215, 210, 200], [60, 110, 170], [120, 120, 120], [150, 140, 90]], np.uint8); Image.fromarray(pal[c[::4, ::4]]).save(RAW + "/look_classes.png")
