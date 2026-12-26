"""The land under the game: the real Haldwani area (tools/geo/haldwani.npz), squeezed onto a 1200 m map.
Imported by gen_world.py; `python tools/terrain.py <out.png>` prints the checks and draws the resource map.

North to south, as in reality:
  Kumaon hills   - Naini Tal, Bhim Tal; limestone, oak and pine, apples, herbs; rivers run in gorges
  Bhabar         - the gravel apron at their foot: the Gaula spreads out over sand and boulders, small streams
                   sink into the gravel and vanish; Haldwani, Motahaldu; canals, orchards, sal forest
  Terai          - the sunk water comes back up as springs: rice, wheat, sugar cane; Lalkuan, Pantnagar
Real: relief, forest / field / town cover, rivers, canals, highway, lakes, the old Kaladhungi iron workings.
Made up for the game: copper, silver, gold and crystal deposits, and all tonnages (see docs/WORLD.md).
Deposits follow the rules real ones do: only in their setting, clustered, lognormal sizes with a few giants."""
import json, math, os, sys
import numpy as np
from scipy.ndimage import zoom, gaussian_filter

HERE = os.path.dirname(os.path.abspath(__file__))
SPAN, N = 1200.0, 300
CELL = SPAN / N
WORLD = 570.0       # half-size of the walkable square
CORE = 262.0        # half-size of the original map (its zones and roads stay flat, where they were)
ax_ = (np.arange(N) + 0.5) * CELL - SPAN / 2
X, Z = np.meshgrid(ax_, ax_)
G = np.load(os.path.join(HERE, "geo/haldwani.npz"))
ELEV = G["elev"].astype(float)                                       # real metres above the sea
COVER = {k: G[k] / 255.0 for k in G.files if k != "elev"}

# The Gaula's real course; between Kathgodam and Motahaldu it is pushed east, round the game's old city.
GAULA = [(640, -252), (500, -250), (414, -222), (396, -140), (335, -160), (285, -215), (225, -258), (165, -252), (138, -215), (150, -170), (166, -120), (171, -60), (172, 20), (167, 90),
         (160, 140), (166, 190), (170, 235), (150, 285), (135, 320), (127, 380), (130, 430), (140, 475), (172, 510), (190, 560), (185, 640)]
SUKHI = [(402, -70), (352, 30), (292, 150), (310, 215), (360, 262), (362, 372), (384, 480), (408, 640)]         # "the dry river"
NIHAL = [(-352, -285), (-392, -204), (-424, -84), (-426, 72), (-480, 228), (-504, 300), (-520, 420), (-530, 640)]
# name, course, water width, gravel bed width, first z where a sunk stream runs again (None = never sinks)
RIVERS = [("Gaula", GAULA, 9.0, 24.0, None), ("Sukhi", SUKHI, 7.0, 15.0, 300.0), ("Nihal", NIHAL, 7.0, 14.0, 200.0)]

# id -> shown name, x, z, radius, height of its plateau, why it is there
TOWNS = {
 "nainital":   ("Nainital", -235, -470, 52, 38.0, "A lake town in a bowl of hills, 1,938 m up."),
 "bhimtal":    ("Bhimtal", 95, -375, 48, 22.0, "The biggest lake in the hills, with an island in it."),
 "kaladhungi": ("Kaladhungi", -345, -100, 42, 0.0, "Old iron country at the forest's edge."),
 "motahaldu":  ("Motahaldu", -72, 306, 54, 0.0, "Farms and canals. Haldwani's first township stood here."),
 "lalkuan":    ("Lalkuan", -35, 455, 50, 0.0, "Railway junction and mills, where the springs come up."),
 "pantnagar":  ("Pantnagar", -222, 506, 48, 0.0, "The farming university and its wide wheat fields."),
 "chorgalia":  ("Chorgalia", 445, 150, 42, 0.0, "Forest village in the sal woods."),
}

def smooth(a, b, v):
    t = np.clip((v - a) / (b - a), 0, 1); return t * t * (3 - 2 * t)
def noise(seed, cells, octaves=4):
    rng = np.random.default_rng(seed); out = np.zeros((N, N)); amp = 1.0; tot = 0.0
    for _ in range(octaves):
        g = rng.random((cells + 3, cells + 3)); out += zoom(g, N / cells, order=3)[:N, :N] * amp; tot += amp; amp *= 0.5; cells *= 2
    return out / tot
def seg(px, pz, a, b):
    """Distance to segment a-b and the position along it (0..1)."""
    dx, dz = b[0] - a[0], b[1] - a[1]; t = np.clip(((px - a[0]) * dx + (pz - a[1]) * dz) / (dx * dx + dz * dz), 0, 1)
    return np.hypot(px - a[0] - dx * t, pz - a[1] - dz * t), t
def line_dist(px, pz, pts): return np.minimum.reduce([seg(px, pz, a, b)[0] for a, b in zip(pts, pts[1:])])
def seg1(px, pz, a, b):
    """seg() for one point, without numpy (much faster)."""
    dx, dz = b[0] - a[0], b[1] - a[1]; t = max(0.0, min(1.0, ((px - a[0]) * dx + (pz - a[1]) * dz) / (dx * dx + dz * dz)))
    return math.hypot(px - a[0] - dx * t, pz - a[1] - dz * t)
def line1(px, pz, pts): return min(seg1(px, pz, a, b) for a, b in zip(pts, pts[1:]))
def cell(x, z): return min(max(int((z + SPAN / 2) / CELL), 0), N - 1), min(max(int((x + SPAN / 2) / CELL), 0), N - 1)

D_RIVER = {r[0]: line_dist(X, Z, r[1]) for r in RIVERS}
D_BED = np.minimum.reduce([D_RIVER[r[0]] - r[3] / 2 for r in RIVERS])
_core = np.maximum(np.abs(X), np.abs(Z))
_n1, _n2, _n3 = noise(3, 9), noise(5, 16), noise(8, 5)

def raw_height():
    """Game height from the real relief: plains stay flat, 1,938 m (Naini Tal) becomes 38 m."""
    h = 40.0 * np.clip((ELEV - 640) / 1300, 0, None) ** 0.95
    return h * smooth(CORE, CORE + 45, _core) * smooth(4, 40, D_BED)
BASE = raw_height()

def height_map(roads=()):
    """BASE with a level place under every town and graded roads. roads: [[(x, z, y), ...], width]"""
    h = BASE.copy()
    for pts, w in roads:
        best = np.full((N, N), 1e9); y = np.zeros((N, N))
        for a, b in zip(pts, pts[1:]):
            d, t = seg(X, Z, a, b); yy = a[2] + (b[2] - a[2]) * t; m = d < best; best[m] = d[m]; y[m] = yy[m]
        k = smooth(w / 2 + 16, w / 2 + 3.5, best); h = h * (1 - k) + y * k
    for _, x, z, r, y, _why in TOWNS.values():
        k = smooth(r + 26, r + 3, np.hypot(X - x, Z - z)); h = h * (1 - k) + y * k
    h[h < 0.12] = 0.0
    return h

def sample(h, x, z):
    """Same triangles as terrain.gd draws, so things stand on the ground."""
    u, v = (x + SPAN / 2) / CELL - 0.5, (z + SPAN / 2) / CELL - 0.5
    j, i = min(max(int(u), 0), N - 2), min(max(int(v), 0), N - 2); fx, fz = min(max(u - j, 0), 1), min(max(v - i, 0), 1)
    a, b, c, d = h[i, j], h[i, j + 1], h[i + 1, j], h[i + 1, j + 1]
    return float(a + (b - a) * fx + (c - a) * fz) if fx + fz <= 1 else float(d + (c - d) * (1 - fx) + (b - d) * (1 - fz))

# ---------------------------------------------------------------- climate: the monsoon comes from the south-east
_e = gaussian_filter(ELEV, 5) / 40.0; _gz, _gx = np.gradient(_e, CELL)
_lift = np.clip(-0.55 * _gx - 0.83 * _gz, 0, 1.2)
RAIN = gaussian_filter(np.clip(0.46 + 0.5 * _lift + 0.12 * (_n1 - 0.5) + 0.10 * (X + Z) / 1200 - 0.10 * smooth(1500, 2300, ELEV), 0, 1), 4)   # wettest where air first climbs
SPRINGS = smooth(250, 340, Z)                                                    # the Terai: water back at the surface
flat = np.exp(-BASE / 4); FOREST = gaussian_filter(COVER["forest"], 1)
_open = 1 - 0.85 * FOREST; hills = smooth(6, 22, BASE)
_land = (D_BED > 2).astype(float)
_kala = np.exp(-(((X + 400) / 90) ** 2 + ((Z + 190) / 90) ** 2))                  # Kaladhungi / Dechauri iron workings
P = {
 "wheat":     flat * _open * (0.45 + 0.55 * SPRINGS),
 "rice":      flat * _open * SPRINGS * RAIN * 1.6,
 "sugarcane": flat * _open * SPRINGS,
 "vegetables": flat * _open * np.exp(-(np.hypot(X + 60, Z - 200) / 240) ** 2) + 0.4 * hills * _open,
 "mango":     flat * _open * smooth(420, 260, Z), "litchi": flat * _open * smooth(400, 230, Z),
 "apple":     smooth(14, 26, BASE) * (0.4 + _open),
 "milk":      flat * _open * np.exp(-(np.hypot(X + 40, Z - 380) / 170) ** 2),
 "wood":      FOREST * (0.5 + 0.5 * RAIN),
 "herbs":     hills * (0.4 + RAIN), "berries": hills * FOREST, "mushroom": FOREST * smooth(0.45, 0.6, RAIN),
 "fish":      np.exp(-(np.abs(D_RIVER["Gaula"] - 9) / 5) ** 2) * SPRINGS + 2 * np.exp(-(np.hypot(X + 235, Z + 470) / 30) ** 2) + 2 * np.exp(-(np.hypot(X - 95, Z + 375) / 30) ** 2),
 "stone":     np.exp(-(np.abs(D_RIVER["Gaula"] - 15) / 7) ** 2) * smooth(420, 300, Z) * smooth(-300, -200, Z) + 0.15 * hills,   # river boulders
 "limestone": hills * smooth(-20, -160, X) * smooth(0.42, 0.6, _n1) + 0.5 * hills * smooth(0.5, 0.65, _n1),
 "iron_ore":  _kala * (0.3 + smooth(0.45, 0.6, _n2)),
 "copper_ore": smooth(8, 20, BASE) * smooth(250, 340, X) * smooth(0.4, 0.6, _n2),
 "silver_ore": smooth(16, 30, BASE) * smooth(200, 300, X) * smooth(0.45, 0.62, _n1),
 "gold_ore":  smooth(18, 32, BASE) * smooth(280, 380, X) * smooth(0.45, 0.62, _n3),
 "crystal":   smooth(22, 36, BASE) * smooth(0.45, 0.62, _n2),
}
# clusters, deposits per cluster, median size (kt), spread, reference grade %
ORES = {"stone": (6, 3, 400, 0.6, 100.0), "limestone": (4, 3, 260, 0.8, 90.0), "iron_ore": (3, 3, 120, 0.9, 45.0), "copper_ore": (3, 3, 40, 1.1, 1.2),
        "silver_ore": (2, 3, 5, 1.0, 0.03), "gold_ore": (2, 2, 1.6, 1.1, 0.0006), "crystal": (3, 2, 1.5, 0.9, 0.4)}
LIVING = {"wheat": 7, "rice": 6, "sugarcane": 6, "vegetables": 5, "mango": 5, "litchi": 4, "apple": 6, "wood": 22, "herbs": 9, "berries": 8, "mushroom": 8, "fish": 8}

def bend_spots(pts, w):
    """Inside of each bend: water slows there and drops the heavy grains it carries (placer gold)."""
    out = []
    for a, b, c in zip(pts, pts[1:], pts[2:]):
        u = np.array(b, float) - a; v = np.array(c, float) - b; u /= np.hypot(*u); v /= np.hypot(*v); turn = u[0] * v[1] - u[1] * v[0]
        if abs(turn) < 0.25: continue
        i = v - u; i /= np.hypot(*i); out.append((b[0] + i[0] * w * 0.42, b[1] + i[1] * w * 0.42, abs(turn)))
    return out

def deposits(blocked, h, seed=41):
    """[{kind, x, z, size, grade, origin}]. blocked(x, z, pad): towns, roads."""
    rng = np.random.default_rng(seed); out = []
    gz, gx = np.gradient(h, CELL); steep = np.hypot(gx, gz)
    inside = (_core < WORLD - 26) & (_core > CORE + 6) & (steep < 0.62)
    cdf = {k: np.cumsum((np.clip(p, 0, None) * inside) ** 2) for k, p in P.items()}
    def pick(kind):
        k = min(int(np.searchsorted(cdf[kind], rng.random() * cdf[kind][-1])), N * N - 1); return float(X.flat[k] + rng.uniform(-2, 2)), float(Z.flat[k] + rng.uniform(-2, 2))
    def ok(kind, x, z, r, gap):
        i, j = cell(x, z)
        if not inside[i, j] or blocked(x, z, r) or min(float(D_RIVER[q[0]][i, j]) - q[2] / 2 for q in RIVERS) < 3.5: return False
        if kind not in ("stone", "gold_ore", "fish") and D_BED[i, j] < 5: return False
        return all(math.hypot(x - d["x"], z - d["z"]) > gap for d in out)
    for kind, (parents, kids, med, sig, grade) in ORES.items():
        for _c in range(parents):
            for _ in range(400):
                cx, cz = pick(kind)
                if ok(kind, cx, cz, 5, 17): break
            else: continue
            n = 1 + rng.poisson(kids - 1); placed = tries = 0
            while placed < n and tries < 60:
                x, z = (cx, cz) if tries == 0 else (cx + rng.normal(0, 26), cz + rng.normal(0, 26)); tries += 1
                if not ok(kind, x, z, 5, 17) or P[kind][cell(x, z)] < 0.06: continue
                size = med * math.exp(rng.normal(0, sig)) * (1 + (min(rng.pareto(1.3), 7) if rng.random() < 0.15 else 0))
                out.append(dict(kind=kind, x=round(x, 1), z=round(z, 1), size=round(size, 2), grade=float("%.2g" % (grade * (size / med) ** -0.2)), origin="vein")); placed += 1
    for k, (x, z, turn) in enumerate(q for q in bend_spots(GAULA, 24) if abs(q[0]) > CORE + 6 or abs(q[1]) > CORE + 6):
        if abs(x) < WORLD - 26 and abs(z) < WORLD - 26 and not blocked(x, z, 1):
            out.append(dict(kind="gold_ore", x=round(x, 1), z=round(z, 1), size=round(turn * math.exp(-k * 0.2) * math.exp(rng.normal(0, 0.4)), 2), grade=0.0002, origin="placer"))
    for kind, n in LIVING.items():
        got = tries = 0
        while got < n and tries < 1500:
            tries += 1; x, z = pick(kind)
            if ok(kind, x, z, 7, 19 if kind != "fish" else 30):
                out.append(dict(kind=kind, x=round(x, 1), z=round(z, 1), size=round(float(P[kind][cell(x, z)]) * 10, 1), grade=100.0, origin="living")); got += 1
    return sorted(out, key=lambda d: (d["kind"], -d["size"]))

def endowment(x, z, r=150.0):
    """Share of each resource a town at (x, z) can reach: potential weighted by distance."""
    w = np.exp(-(np.hypot(X - x, Z - z) / (r * 0.6)) ** 2) * _land; w /= w.sum()
    return {k: round(float((np.clip(p, 0, 1) * w).sum()), 4) for k, p in P.items()}

COL = {"wheat": "#f0d060", "rice": "#a8e070", "sugarcane": "#60b040", "vegetables": "#e08040", "mango": "#ffb020", "litchi": "#ff5070", "apple": "#e02030", "milk": "#fff8e8", "wood": "#1c6028", "herbs": "#60e0a0", "berries": "#b030a0",
       "mushroom": "#c090e0", "fish": "#40a0ff", "stone": "#c8c8c0", "limestone": "#f4f0e0", "iron_ore": "#a03830", "copper_ore": "#ff8040", "silver_ore": "#d8e0ff", "gold_ore": "#ffe020", "crystal": "#80f0ff"}
def picture(path, h, roads=(), size=1024, deps=(), labels=False):
    """The atlas map: relief, forest, rivers, lakes, roads."""
    from PIL import Image, ImageDraw
    real = gaussian_filter(ELEV, 0.7); gz, gx = np.gradient(real, CELL); shade = np.clip(1 + (gx * 0.75 + gz * 0.55) * 0.055, 0.55, 1.4)[..., None]
    base = np.array([0.56, 0.52, 0.33]) * (1 - RAIN[..., None] * 0.35) + np.array([-0.05, 0.03, -0.03]) * SPRINGS[..., None]
    f = FOREST[..., None] * 0.8; base = base * (1 - f) + np.array([0.18, 0.31, 0.17]) * f
    k = smooth(1900, 2700, real)[..., None] * 0.55; base = base * (1 - k) + np.array([0.68, 0.64, 0.58]) * k
    im = Image.fromarray((np.clip(base * shade, 0, 1) * 255).astype(np.uint8)).resize((size * 2, size * 2), Image.LANCZOS); d = ImageDraw.Draw(im)
    q = lambda x, z: ((x / SPAN + 0.5) * size * 2, (z / SPAN + 0.5) * size * 2); s = size * 2 / SPAN
    for _, pts, w, bed, back in RIVERS:
        d.line([q(*p) for p in pts], fill="#c9bfa4", width=int(bed * s), joint="curve")
        wet = [p for p in pts if back is None or p[1] >= back]; d.line([q(*p) for p in wet], fill="#4d8fa8", width=int((w + 3) * s), joint="curve")
    for pts, w in roads: d.line([q(p[0], p[1]) for p in pts], fill="#e6d3a0", width=max(3, int(w * 0.8 * s)), joint="curve")
    for x in deps:
        a, b = q(x["x"], x["z"]); r = (3 + 1.1 * math.log1p(x["size"]) if x["origin"] == "vein" else 5) * size / 700; d.ellipse([a - r, b - r, a + r, b + r], fill=COL[x["kind"]], outline="black")
    if labels:
        for t in TOWNS.values():
            a, b = q(t[1], t[2]); r = t[3] * s; d.ellipse([a - r, b - r, a + r, b + r], outline="white", width=4); d.text((a - 40, b - 8), t[0], fill="white", font_size=30)
    im.resize((size, size), Image.LANCZOS).save(path, optimize=True)

if __name__ == "__main__":
    def blocked(x, z, pad=0): return any(math.hypot(x - t[1], z - t[2]) < t[3] + pad for t in TOWNS.values())
    h = height_map(); deps = deposits(blocked, h)
    for k in list(ORES) + list(LIVING):
        d = [q["size"] for q in deps if q["kind"] == k]; print(f"{k:11s} n={len(d):2d}" + (f"  biggest holds {max(d) / sum(d):.0%}" if d else "  NONE"))
    print("max height %.0f" % h.max(), {k: (int(ELEV[cell(t[1], t[2])]), round(float(BASE[cell(t[1], t[2])]), 1), round(float(RAIN[cell(t[1], t[2])]), 2)) for k, t in TOWNS.items()})
    picture(sys.argv[1], h, deps=deps, labels=True)
