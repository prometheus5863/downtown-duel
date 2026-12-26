# The land around the original map: hills, rivers, seven towns, the farm, forest and every resource deposit.
# Run by gen_world.py (exec: shares its helpers and node lists). Land model: tools/terrain.py.

# ---------------------------------------------------------------- roads: (x, z, height)
NEW_ROADS = [([(-12, -205, 0), (-30, -240, 0), (-45, -300, 6), (-120, -335, 15), (-190, -365, 25), (-243, -374, 31), (-246, -418, 38)], 6),       # Kathgodam -> Nainital
             ([(92, -205, 0), (100, -250, 0), (126, -290, 9), (100, -326, 22)], 6),                                                              # Kathgodam -> Bhimtal
             ([(48, -385, 22), (-10, -424, 30), (-90, -452, 36), (-184, -470, 38)], 5),                                                          # Bhimtal -> Nainital
             ([(-224, -104, 0), (-303, -100, 0)], 6),                                                                                            # Fatehpur -> Kaladhungi
             ([(-11, 204, 0), (-4, 248, 0), (-12, 300, 0), (-18, 350, 0), (-20, 406, 0)], 8),                                                    # the highway: Haldwani -> Motahaldu -> Lalkuan
             ([(-84, 458, 0), (-130, 478, 0), (-175, 500, 0)], 6),                                                                               # Lalkuan -> Pantnagar
             ([(-126, 306, 0), (-250, 318, 0), (-330, 200, 0), (-362, 60, 0), (-346, -58, 0)], 5),                                               # Motahaldu -> forest -> Kaladhungi
             ([(246, 112, 0), (330, 132, 0), (404, 150, 0)], 6),                                                                                 # Gaulapar -> Chorgalia
             ([(440, 192, 0), (420, 330, 0), (250, 432, 0), (130, 436, 0), (15, 452, 0)], 5)]                                                    # Chorgalia -> over the Gaula -> Lalkuan
HMAP = TR.height_map(NEW_ROADS)
def ground(x, z): return TR.sample(HMAP, x, z)
for pts, w in NEW_ROADS: road(R, [(x, z) for x, z, _ in pts], w)
ZONE_DISCS += [(t[1], t[2], t[3]) for t in TR.TOWNS.values()]

LAND = group("Land", W)
_cm = np.clip(HMAP * 100, 0, 65535).astype("<u2")
json.dump(dict(n=TR.N, cell=TR.CELL, cm=base64.b64encode(zlib.compress(_cm.tobytes(), 9)).decode()), open(os.path.join(P, "data/height.json"), "w"))
nodes.append(f'[node name="Hills" type="Node3D" parent="{LAND}"]\nscript = ExtResource("{ext_id("scripts/terrain.gd", "Script")}")\nmaterial = SubResource("ground_mat")\n')
rm_ = sub("river_mat", f'[sub_resource type="ShaderMaterial" id="ID"]\nshader = ExtResource("{ext_id("shaders/river.gdshader", "Shader")}")\nshader_parameter/detail = ExtResource("{ext_id("assets/generated/detail.png", "Texture2D")}")\n')
for nm, pts, w, bed, back in TR.RIVERS:
    wet = [p for p in pts if back is None or p[1] >= back]
    if back is not None:                                       # the spring where the sunk stream comes back up
        a = [p for p in pts if p[1] < back][-1]; b = wet[0]; t = (back - a[1]) / (b[1] - a[1]); wet = [(a[0] + (b[0] - a[0]) * t, back)] + wet
    nodes.append(f'[node name="{nm}" type="MeshInstance3D" parent="{LAND}" groups=["water"]]\nscript = ExtResource("{ext_id("scripts/river.gd", "Script")}")\n'
                 f'points = PackedVector3Array({", ".join(f"{x:.1f}, {max(ground(x, z), 0) + 0.05:.2f}, {z:.1f}" for x, z in wet)})\nwidth = {w}\nmaterial = SubResource("{rm_}")\n')

# ---------------------------------------------------------------- helpers
def town(tid):
    """Group for one town, lifted to its plateau; everything inside uses y = 0 for the town's ground."""
    name, x, z, r, y, _ = TR.TOWNS[tid]; g = group(name, W); BASE_Y[g] = y
    if y: nodes[-1] += f"position = Vector3(0, {y}, 0)\n"
    return g, x, z

def scatter(parent, rel, pts, col=None, reach=190, tint=None, stretch=None, shadows=True):
    """pts = [(x, y, z, yaw, scale)], drawn by scripts/scatter.gd."""
    if not pts: return
    s = (f'[node name="{uname("Scatter")}" type="Node3D" parent="{parent}"]\nscript = ExtResource("{ext_id("scripts/scatter.gd", "Script")}")\nmodel_scene = ExtResource("{ext_id(rel)}")\n'
         f'xf = PackedFloat32Array({", ".join("%.2f" % v for p in pts for v in p)})\nreach = {reach}.0\n')
    if col: s += f"col = {f3(col)}\n"
    if tint: s += f"tint = Color({tint[0]}, {tint[1]}, {tint[2]}, 1)\n"
    if stretch: s += f"stretch = {f3(stretch)}\n"
    if not shadows: s += "shadows = false\n"
    nodes.append(s)

def lake(parent, x, z, rx, rz, gap=None):
    """Still water with a shore people and creatures don't cross. gap = (angle, half-width) left open."""
    paint_disc("R", x, z, rx + 2.2, rz + 2.2)
    nodes.append(f'[node name="{uname("Water")}" type="MeshInstance3D" parent="{parent}" groups=["water"]]\nposition = {f3((x, 0.05, z))}\nscale = Vector3({rx}, 1, {rz})\nmesh = SubResource("water_mesh")\ncast_shadow = 0\n')
    n = int((rx + rz) * 0.75)
    for k in range(n):
        a = (k + 0.5) / n * math.tau
        solid(parent, uname("Shore"), x + math.cos(a) * (rx - 1), 1, z + math.sin(a) * (rz - 1), 0.5, 2, math.tau * max(rx, rz) / n + 0.6, -math.atan2(math.sin(a) * rx, math.cos(a) * rz), layer=4)
    pts = [(x + math.cos(a) * (rx + deco.uniform(-0.6, 0.8)), -0.08, z + math.sin(a) * (rz + deco.uniform(-0.6, 0.8)), deco.random() * 6, round(deco.uniform(0.3, 0.7), 2)) for a in [deco.random() * math.tau for _ in range(int((rx + rz)))]]
    scatter(parent, NAT + "Rock_Medium_2.gltf", pts, reach=110)

def cyl(parent, name, x, y, z, r0, r1, h, mat):
    k = f"cyl_{r0}_{r1}_{h}_{mat}".replace(".", "p")
    m = sub(k, f'[sub_resource type="CylinderMesh" id="ID"]\nmaterial = SubResource("{mat}")\ntop_radius = {r1}\nbottom_radius = {r0}\nheight = {h}\nradial_segments = 14\nrings = 1\n')
    nodes.append(f'[node name="{uname(name)}" type="MeshInstance3D" parent="{parent}"]\nposition = {f3((x, y + h / 2, z))}\nmesh = SubResource("{m}")\n')

def temple(parent, x, z, yaw=0.0, s=1.0):
    """Small hill temple: plinth, sanctum, stone spire, a saffron flag."""
    box(parent, "Plinth", x, 0.25 * s, z, 6 * s, 0.5 * s, 6 * s, "m_temple", yaw)
    box(parent, "Sanctum", x, 1.9 * s, z, 3 * s, 2.8 * s, 3 * s, "m_temple", yaw)
    for i, (r0, r1, h) in enumerate([(2.0, 1.6, 1.4), (1.6, 1.05, 1.5), (1.05, 0.4, 1.6)]): cyl(parent, "Spire", x, (3.3 + sum((1.4, 1.5, 1.6)[:i])) * s, z, r0 * s, r1 * s, h * s, "m_temple")
    cyl(parent, "Finial", x, 7.8 * s, z, 0.16 * s, 0.05 * s, 1.0 * s, "m_brass"); box(parent, "Flag", x + 0.5 * s, 8.6 * s, z, 1.0 * s, 0.6 * s, 0.03, "m_saffron", collide=False)
    fx, fz = rot2(0, 3.6 * s, yaw); light(parent, x + fx * 0.5, 2.2 * s, z + fz * 0.5, (1, 0.62, 0.25), 2.4, 9.0)

def tower(parent, bx, bz, yaw, key, floors, style=0):
    """Extra storeys, set back, on top of a building() whose footprint is centred on (bx, bz)."""
    H = bounds(CITY + key + ".gltf")[1][1] - (1.0 if key != "Building_Large_2" else 0.6)
    nx, nz = {"Building_Large_2": (4, 3), "Building_Medium_2_001": (3, 2), "Building_Small_1": (2, 2)}[key]
    wall = [("Brick_RedWhite_DoubleWindow", 4), ("Metal_Window", 4), ("Brick_Window_CurvedDouble", 4)][style % 3][0]; w, d = nx * 4, nz * 4; pts = []
    for f in range(floors):
        for i in range(nx):
            for s, a in ((1, 0.0), (-1, math.pi)):
                ox, oz = rot2(-w / 2 + 2 + 4 * i, s * d / 2, yaw); pts.append((bx + ox, H + 3 * f, bz + oz, yaw + a, 1))
        for i in range(nz):
            for s, a in ((1, math.pi / 2), (-1, -math.pi / 2)):
                ox, oz = rot2(s * w / 2, -d / 2 + 2 + 4 * i, yaw); pts.append((bx + ox, H + 3 * f, bz + oz, yaw + a, 1))
    FACADES.setdefault((parent, wall), []).extend(pts)
    top = H + 3 * floors
    box(parent, "TowerRoof", bx, top + 0.15, bz, w + 0.7, 0.5, d + 0.7, "m_iron", yaw, collide=False); solid(parent, uname("TowerCol"), bx, (H + top) / 2, bz, w, top - H, d, yaw)
    ox, oz = rot2(w * 0.25, 0, yaw); cyl(parent, "WaterTank", bx + ox, top + 0.4, bz + oz, 1.1, 1.1, 1.7, "m_tank")        # the black roof tank every Indian town has
FACADES = {}
tower = since(3, tower)

def market(parent, tid, x, z, yaw):
    """A town's market stall (scripts/market.gd): sells what the simulation says the town has."""
    ox, oz = rot2(0, -1.3, yaw)
    place(parent, FP + "Stall_Empty.gltf", x, z, yaw, collide="box", name="Stall_" + tid, scale=1.15)
    for k, m in enumerate(("FarmCrate_Apple", "FarmCrate_Carrot", "Bag", "Barrel_Apples")):
        dx, dz = rot2(-1.8 + 1.2 * k if k < 3 else 2.0, 0.9 if k < 3 else -0.2, yaw); place(parent, FP + m + ".gltf", x + dx, z + dz, yaw + k)
    parts, tex, hair = LOOKS[len(MARKETS) % len(LOOKS)]
    nodes.append(f'[node name="Market_{tid}" type="Node3D" parent="{parent}"]\nposition = {f3((x + ox, 0.03, z + oz))}\nrotation = Vector3(0, {yaw:.5f}, 0)\nscript = ExtResource("{ext_id("scripts/market.gd", "Script")}")\n'
                 f'town = "{tid}"\nmodel_scene = ExtResource("{ext_id(UAL)}")\nparts = Array[PackedScene]([{", ".join(chr(69) + chr(120) + chr(116) + "Resource(" + chr(34) + ext_id(p) + chr(34) + ")" for p in parts)}])\nhair_color = Color({hair[0]}, {hair[1]}, {hair[2]}, 1)\n'
                 + (f'outfit_tex = ExtResource("{ext_id(tex, "Texture2D")}")\n' if tex else ""))
    MARKETS[tid] = (x, z)
MARKETS = {}

def growth(parent, tid, tier=0, ages=(0, 9)):
    """Things that only stand once the town has grown to `tier`, or during some ages (scripts/growth.gd)."""
    nm = uname("Growth"); BASE_Y[f"{parent}/{nm}"] = base_y(parent)
    nodes.append(f'[node name="{nm}" type="Node3D" parent="{parent}"]\nscript = ExtResource("{ext_id("scripts/growth.gd", "Script")}")\ntown = "{tid}"\ntier = {tier}\nfirst_age = {ages[0]}\nlast_age = {ages[1]}\n')
    return f"{parent}/{nm}"

def crop(parent, rel, x0, z0, nx, nz, step, scale, tint=None, soil="R", stretch=None, reach=100, y=0.0):
    paint_rect(soil, x0 + (nx - 1) * step / 2, z0 + (nz - 1) * step / 2, nx * step + 0.6, nz * step + 0.6)
    scatter(parent, rel, [(x0 + i * step + deco.uniform(-0.15, 0.15) * step, y, z0 + j * step + deco.uniform(-0.15, 0.15) * step, deco.random() * 6.28, round(scale * deco.uniform(0.85, 1.15), 2)) for i in range(nx) for j in range(nz)], reach=reach, tint=tint, stretch=stretch, shadows=False)

fpr = lambda m: FP + m + ".gltf"
def bits(parent, items):
    for m, x, z, *r in items: place(parent, fpr(m), x, z, r[0] if r else deco.random() * 6, collide="box" if m not in ("Bucket_Wooden_1", "Rope_1", "Bag", "Pot_1") else None)
def house_ring(parent, cx, cz, rx, rz, angs, loot_at=()):
    for k, a in enumerate(angs):
        x, z = cx + math.cos(a) * rx, cz + math.sin(a) * rz
        w, d = [(6, 6), (6, 8), (8, 8)][k % 3]; house(x, z, w, d, facing(cx, cz, x, z), "plaster" if k % 2 else "brick", parent, dict(coins=60, xp=25) if k in loot_at else None)

# ---------------------------------------------------------------- NAINITAL: the lake town
NT, x, z = town("nainital")
sign(NT, "NAINITAL", x - 4, z + 47, 9)
paint_disc("G", x, z, 26, 34); lake(NT, x, z, 15, 23)
house_ring(NT, x, z, 36, 40, [0.35, 0.8, 2.3, 2.75, 3.5, 3.95, 5.6], (1,))
building(NT, CITY + "Building_Small_1.gltf", x - 38, z + 2, math.pi / 2, "cafe", dict(coins=90, xp=35))
g_ = growth(NT, "nainital", 2); house(x + 38, z - 12, 8, 8, -math.pi / 2, "brick", g_); house(x + 12, z + 42, 6, 8, math.pi, "plaster", g_)
temple(NT, x + 3, z - 32, 0.0, 1.1)
for k in range(12): a = k / 12 * math.tau; lamp(NT, x + math.cos(a) * 21.5, z + math.sin(a) * 29.5)
for a in (0.15, 1.2, 2.0, 3.0, 4.2, 5.2): bx, bz = x + math.cos(a) * 18.5, z + math.sin(a) * 26.5; place(NT, fpr("Bench"), bx, bz, facing(x, z, bx, bz), collide="box")
market(NT, "nainital", x + 23.5, z + 6, -math.pi / 2)
for (dx, dz), nm, mdl, sc, hp in [((22, -14), "Lake Glub", MON + "Flying/glTF/Glub.gltf", 0.55, 120), ((-21, 17), "Mall Road Pigeon", MON + "Flying/glTF/Pigeon.gltf", 0.5, 90), ((10, 30), "Naina Fox", MON + "Blob/glTF/Dog.gltf", 0.55, 110)]:
    monster(NT, nm, x + dx, z + dz, mdl, sc, hp, wander=4)

# ---------------------------------------------------------------- BHIMTAL: the wide lake with an island
BT, x, z = town("bhimtal")
sign(BT, "BHIMTAL", x + 5, z + 44, 9)
paint_disc("G", x, z, 29, 25); lake(BT, x, z, 21, 16); paint_disc("R", x, z, 5)
cyl(BT, "Island", x, -0.6, z, 5.6, 4.6, 1.0, "m_temple"); temple(BT, x, z, 0.3, 0.75)
house_ring(BT, x, z, 38, 34, [0.5, 1.05, 2.1, 2.7, 3.6, 5.5], (3,))
building(BT, CITY + "Building_Medium_2_001.gltf", x - 6, z - 34, 0.0, "library", dict(coins=80, xp=30))
g_ = growth(BT, "bhimtal", 2); house(x + 38, z - 3, 8, 8, -math.pi / 2, "plaster", g_); house(x + 17, z - 36, 6, 6, 0.0, "brick", g_)
for k in range(10): a = k / 10 * math.tau; lamp(BT, x + math.cos(a) * 25.5, z + math.sin(a) * 21)
market(BT, "bhimtal", x - 2, z + 22.5, 0.0)
for (dx, dz), nm, mdl, sc, hp in [((26, 14), "Reed Glub", MON + "Flying/glTF/Glub_Evolved.gltf", 0.55, 150), ((-26, 12), "Bhimtal Bunny", BG + "Bunny.gltf", 0.5, 110), ((-14, -23), "Hill Alpaking", MON + "Flying/glTF/Alpaking.gltf", 0.6, 130)]:
    monster(BT, nm, x + dx, z + dz, mdl, sc, hp, wander=4)

# ---------------------------------------------------------------- KALADHUNGI: iron works in the forest
KL, x, z = town("kaladhungi")
sign(KL, "KALADHUNGI", x + 30, z + 9, 9)
paint_disc("R", x, z, 30); paint_disc("G", x, z, 9)
for dx in (-16, -8): cyl(KL, "Furnace", x + dx, 0, z - 20, 2.4, 1.5, 9.0, "m_brickdark"); solid(KL, uname("FurnaceCol"), x + dx, 3, z - 20, 3.8, 6, 3.8); light(KL, x + dx, 1.8, z - 17.2, (1, 0.42, 0.12), 4.0, 10.0)
building(KL, CITY + "Building_Small_1.gltf", x + 16, z - 22, 0.0, "workshop", dict(coins=85, xp=30))
house_ring(KL, x, z, 29, 29, [0.5, 1.2, 1.9, 2.6, 3.2])
g_ = growth(KL, "kaladhungi", 2); building(g_, CITY + "Building_Medium_2_001.gltf", x - 31, z - 12, math.pi / 2, "workshop")
bits(KL, [("Anvil_Log", x - 6, z - 14), ("Crate_Metal", x - 12, z - 14.5), ("Crate_Metal", x - 11, z - 13), ("Barrel", x + 6, z - 12), ("Workbench", x - 1, z - 15, 0.0), ("Crate_Wooden", x + 7.5, z - 11)])
place(KL, MED + "Prop_Wagon.gltf", x - 18, z - 8, 0.8, collide="box")
for a in (0.3, 1.8, 3.4, 5.0): lamp(KL, x + math.cos(a) * 12, z + math.sin(a) * 12)
market(KL, "kaladhungi", x + 1, z + 7, math.pi)
for (dx, dz), nm, mdl, sc, hp in [((-14, 6), "Ore Goleling", MON + "Flying/glTF/Goleling.gltf", 0.6, 160), ((14, -6), "Smith Orc", B + "Orc.gltf", 0.6, 170), ((8, 14), "Sal Cat", B + "Cat.gltf", 0.5, 90)]:
    monster(KL, nm, x + dx, z + dz, mdl, sc, hp, wander=5)

# ---------------------------------------------------------------- MOTAHALDU: campus, village, and the farm between campus and highway
MH_, x, z = town("motahaldu")
sign(MH_, "MOTAHALDU", x + 50, z - 46, 9)
building(MH_, CITY + "Building_Large_2.gltf", x - 45, z - 18, math.pi / 2, "library", dict(coins=100, xp=40))          # the hill university's campus, on the west side
building(MH_, CITY + "Building_Medium_2_001.gltf", x - 44, z + 12, math.pi / 2, "office")
paint_rect("G", x - 32, z - 3, 5, 52); sign(MH_, "HILL UNIVERSITY CAMPUS", x - 34, z - 3, 8)
for dz in (-22, -10, 2, 14): lamp(MH_, x - 29.5, z + dz)
FARM = group("Farm", MH_)
fx, fz = x - 1, z + 2                                                                                                   # middle of the farm
sign(FARM, "YOUR FARM", fx + 8, fz - 7, 5)
house(fx, fz - 13, 8, 10, 0.0, "plaster", FARM, dict(coins=50, xp=20))                                                 # farmhouse
paint_rect("R", fx, fz - 3, 22, 10); paint_rect("R", fx + 26, fz - 3, 34, 3.4)                                          # yard and the track to the highway
crop(FARM, NAT + "Grass_Wispy_Tall.gltf", fx - 24, fz + 7, 14, 16, 1.15, 0.72, (2.6, 1.9, 0.75))                       # wheat
crop(FARM, NAT + "Grass_Wispy_Tall.gltf", fx - 5, fz + 7, 12, 16, 1.0, 0.45, (0.9, 1.5, 0.5))                          # rice
crop(FARM, NAT + "Grass_Wispy_Tall.gltf", fx + 11, fz + 7, 12, 15, 1.1, 1.25, (0.8, 1.15, 0.45), stretch=(0.7, 1.5, 0.7))   # sugar cane
crop(FARM, NAT + "Plant_1.gltf", fx + 13, fz - 22, 9, 10, 1.3, 0.5, (0.9, 1.2, 0.7)); crop(FARM, NAT + "Plant_7.gltf", fx + 26, fz - 22, 6, 10, 1.3, 0.7)      # vegetables
_orch = [(fx - 24 + i * 6.0, fz - 27 + j * 6.0) for i in range(3) for j in range(4)]
scatter(FARM, NAT + "CommonTree_1.gltf", [(a, 0, b, deco.random() * 6, 0.62) for a, b in _orch[:6]], (0.8, 4, 0.8), tint=(1.05, 0.95, 0.6)); scatter(FARM, NAT + "CommonTree_4.gltf", [(a, 0, b, deco.random() * 6, 0.55) for a, b in _orch[6:]], (0.8, 4, 0.8), tint=(1.2, 0.8, 0.8))
paint_rect("R", x + 41, z, 3.2, 100)                                                                                    # irrigation canal beside the highway
nodes.append(f'[node name="Canal" type="MeshInstance3D" parent="{MH_}" groups=["water"]]\nscript = ExtResource("{ext_id("scripts/river.gd", "Script")}")\npoints = PackedVector3Array({x + 41}, 0.05, {z - 50}, {x + 41.5}, 0.05, {z}, {x + 41}, 0.05, {z + 50})\nwidth = 1.8\nmaterial = SubResource("{rm_}")\n')
for dz in range(-48, 50, 8):
    for sx in (-1.5, 1.5): place(MH_, MED + "Prop_ExteriorBorder_Straight1.gltf", x + 41 + sx, z + dz, math.pi / 2, scale=1.0) if abs(dz + 1) > 5 else None
box(FARM, "PumpHouse", fx + 9, 1.1, fz - 9.5, 2.4, 2.2, 2.2, "m_ceiling"); cyl(FARM, "PumpTank", fx + 9, 2.2, fz - 9.5, 0.8, 0.8, 1.3, "m_tank"); lamp(FARM, fx + 5.5, fz - 6)
bits(FARM, [("FarmCrate_Carrot", fx - 5, fz - 5.5), ("FarmCrate_Apple", fx - 6.2, fz - 5.2), ("Barrel", fx + 5.8, fz - 8), ("Bucket_Wooden_1", fx + 7, fz - 6.8), ("Bag", fx - 7.4, fz - 5.8), ("Bench", fx + 2.9, fz - 7.0, 0.0)])
place(FARM, MED + "Prop_Wagon.gltf", fx - 9, fz - 1, 1.2, collide="box")
for i in range(9): place(FARM, MED + "Prop_WoodenFence_Single.gltf", fx - 26.5, fz + 7 + 2.06 * i, math.pi / 2); place(FARM, MED + "Prop_WoodenFence_Single.gltf", fx - 20 + 2.06 * i, fz - 31)
scatter(MH_, NAT + "CommonTree_3.gltf", [(x + 32, 0, z - 34, 0.6, 2.1)], (1.0, 3, 1.0), reach=400, tint=(1.0, 1.1, 0.75)); sign(MH_, "THE OLD HALDU TREE", x + 32, z - 34, 5)   # the tree the city is named after
for a, b, w, d, yaw, st in [(x - 12, z - 44, 6, 8, 0.0, "plaster"), (x + 4, z - 45, 6, 6, 0.0, "brick"), (x - 26, z - 40, 6, 6, 0.4, "brick")]: house(a, b, w, d, yaw, st, MH_)
g_ = growth(MH_, "motahaldu", 2); house(x + 18, z - 46, 6, 6, 0.0, "plaster", g_); building(g_, CITY + "Building_Small_1.gltf", x + 30, z + 44, -math.pi / 2, "workshop")
market(MH_, "motahaldu", x + 34, z - 14, math.pi / 2)
for (dx, dz), nm, mdl, sc, hp in [((-3, -1), "Dairy Alpaking", MON + "Flying/glTF/Alpaking.gltf", 0.6, 110), ((5, -2), "Farm Clucky", B + "Chicken.gltf", 0.42, 45), ((7, 2), "Farm Bok", B + "Chicken.gltf", 0.42, 45), ((-9, 3), "Moti", B + "Dog.gltf", 0.55, 90), ((12, 1), "Field Armabee", MON + "Flying/glTF/Armabee.gltf", 0.5, 80)]:
    monster(FARM, nm, fx + dx, fz + dz, mdl, sc, hp, wander=5)

# ---------------------------------------------------------------- LALKUAN: junction and mills
LK, x, z = town("lalkuan")
sign(LK, "LALKUAN", x + 14, z - 46, 9)
paint_rect("B", x + 14, z - 2, 9, 94); paint_rect("G", x - 6, z + 4, 30, 14)
building(LK, CITY + "Building_Large_2.gltf", x - 22, z - 22, 0.0, "workshop", dict(coins=110, xp=40)); tower(LK, x - 22, z - 22, 0.0, "Building_Large_2", 0)
building(LK, CITY + "Building_Medium_2_001.gltf", x + 32, z - 18, -math.pi / 2, "office"); building(LK, CITY + "Building_Small_1.gltf", x + 32, z + 4, -math.pi / 2, "cafe")
sci_hall(LK, x - 26, z + 26, 5, 4, [("N", 2)], [("Prop_Barrel_Large", -7, 5, 0), ("Prop_Barrel_Large", -4.5, 5.2, 0), ("Prop_Crate3", 6, 4, 0.3), ("Prop_Computer", 0, 6.4, math.pi)], dict(coins=90, xp=35, dx=7, dz=-4, yaw=0.0))
for dx in (-40, -34): cyl(LK, "Chimney", x + dx, 0, z + 12, 1.5, 0.9, 19.0, "m_brickdark"); solid(LK, uname("ChimneyCol"), x + dx, 4, z + 12, 2.4, 8, 2.4)
house_ring(LK, x, z, 40, 40, [1.15, 1.6, 4.5])
g_ = growth(LK, "lalkuan", 2); building(g_, CITY + "Building_Medium_2_001.gltf", x + 32, z + 26, -math.pi / 2, "library")
RAILX = x + 47                                                                                                          # railway: sleepers and rails, south from Haldwani's edge
box(LK, "Platform", RAILX - 2.9, 0.35, z - 36, 2.6, 0.7, 18, "m_ceiling")
for dz in (-41, -36, -31): lamp(LK, RAILX - 3.2, z + dz)
for dx in (-0.8, 0.8): box(LAND, "Rail", RAILX + dx, 0.14, z - 20, 0.09, 0.14, 270, "m_iron", collide=False)
[box(LAND, "Sleeper", RAILX, 0.06, z - 20 - 134 + k * 3.4, 2.5, 0.1, 0.35, "m_wood", collide=False) for k in range(80)]
for dz in (-40, -18, 8, 30): lamp(LK, x + 8.5, z + dz)
market(LK, "lalkuan", x - 6, z + 8, math.pi)
for (dx, dz), nm, mdl, sc, hp in [((-10, -4), "Mill Blob", B + "GreenBlob.gltf", 0.6, 150), ((2, 26), "Junction Ninja", B + "Ninja.gltf", 0.6, 170), ((-2, -36), "Porter Yeti", B + "Yeti.gltf", 0.6, 190)]:
    monster(LK, nm, x + dx, z + dz, mdl, sc, hp, wander=5)

# ---------------------------------------------------------------- PANTNAGAR: farming university
PN, x, z = town("pantnagar")
sign(PN, "PANTNAGAR", x + 38, z - 12, 9)
paint_disc("G", x + 10, z - 6, 12); paint_rect("B", x + 2, z + 40, 86, 9)                                               # airstrip
building(PN, CITY + "Building_Large_2.gltf", x + 10, z - 32, 0.0, "library", dict(coins=95, xp=40)); building(PN, CITY + "Building_Medium_2_001.gltf", x - 14, z - 28, 0.0, "office")
building(PN, CITY + "Building_Small_1.gltf", x + 36, z + 12, -math.pi / 2, "workshop")
sci_hall(PN, x + 12, z + 20, 4, 3, [("N", 1)], [("Prop_Computer", 6, 4.4, math.pi), ("Prop_ItemHolder", -5, 3, 0)])
crop(PN, NAT + "Grass_Wispy_Tall.gltf", x - 44, z - 12, 16, 18, 1.3, 0.75, (2.6, 1.9, 0.75)); crop(PN, NAT + "Grass_Wispy_Tall.gltf", x - 22, z - 12, 12, 18, 1.2, 0.45, (0.9, 1.5, 0.5)); crop(PN, NAT + "Plant_1.gltf", x - 40, z + 15, 16, 8, 1.4, 0.55)
for a, b, yaw in [(x + 34, z - 26, -0.9), (x - 34, z - 30, 0.6)]: house(a, b, 6, 8, yaw, "plaster", PN)
g_ = growth(PN, "pantnagar", 2); building(g_, CITY + "Building_Medium_2_001.gltf", x + 36, z + 32, -math.pi / 2, "library")
for dx in range(-36, 42, 12): lamp(PN, x + dx, z + 34.6, "m_neon", (0.6, 0.85, 1))
for a in (0.4, 2.0, 3.6, 5.2): lamp(PN, x + 10 + math.cos(a) * 11, z - 6 + math.sin(a) * 11)
market(PN, "pantnagar", x + 3, z - 2, math.pi / 2)
for (dx, dz), nm, mdl, sc, hp in [((18, 4), "Seed Mushnub", B + "Mushnub.gltf", 0.5, 130), ((-26, 10), "Paddy Frog", BG + "Frog.gltf", 0.55, 150), ((-6, 30), "Runway Birb", B + "Birb.gltf", 0.55, 120)]:
    monster(PN, nm, x + dx, z + dz, mdl, sc, hp, wander=5)

# ---------------------------------------------------------------- CHORGALIA: the sal forest village
CG, x, z = town("chorgalia")
sign(CG, "CHORGALIA", x - 30, z + 5, 9)
paint_disc("A", x, z, 42); paint_disc("R", x, z, 12)
house_ring(CG, x, z, 26, 26, [0.2, 0.95, 2.2, 3.9, 4.6, 5.5], (2,))
g_ = growth(CG, "chorgalia", 2); building(g_, CITY + "Building_Small_1.gltf", x - 4, z + 31, math.pi, "workshop")
for k in range(7): place(CG, MED + "Roof_Log.gltf", x - 13 + (k % 4) * 1.1 + (k // 4) * 0.55, z - 12, 0, y=-3.75 + (k // 4) * 0.95, collide=None)       # timber stack
solid(CG, "TimberCol", x - 11.2, 0.9, z - 12, 5, 1.8, 10)
place(CG, FP + "Cauldron.gltf", x, z, 0, scale=2.0, collide="box"); light(CG, x, 2.2, z, (1, 0.5, 0.2), 3.0, 12.0)
for a in (0.9, 2.5, 4.1, 5.7): lamp(CG, x + math.cos(a) * 13, z + math.sin(a) * 13)
market(CG, "chorgalia", x + 7, z + 6, -2.4)
for (dx, dz), nm, mdl, sc, hp in [((-8, 8), "Sal Tribal", MON + "Flying/glTF/Tribal.gltf", 0.6, 200), ((12, -10), "Timber Mushnub", B + "Mushnub_Evolved.gltf", 0.55, 190), ((-14, -4), "Nandhaur Hywirl", MON + "Flying/glTF/Hywirl.gltf", 0.55, 180)]:
    monster(CG, nm, x + dx, z + dz, mdl, sc, hp, wander=5)

# ---------------------------------------------------------------- markets of the older quarters
market(D, "haldwani", 5, 11, math.pi); market(U, "kathgodam", UX - 12, UZ + 5.4, math.pi); market(V, "kusumkhera", VX - 1, VZ + 12.4 - 2, math.pi); market(Q, "mandi", QX - 3, QZ - 3, math.pi / 2)
market(N, "bhotia", NX, NZ + 9, math.pi); market(F_, "gaulapar", RX + 11, RZ - 3, -math.pi / 2); market(H_, "fatehpur", HX + 6, HZ + 8, math.pi + 0.6)

# taller Haldwani: extra storeys on the old blocks, and new blocks on free lots beside the main roads
_big = [m for m in re.finditer(r'\[node name="(Building_[A-Za-z0-9_]+?)" parent="(World/(?:Downtown|Uptown))".*?\]\nposition = Vector3\(([-\d.]+), [-\d.]+, ([-\d.]+)\)\n(?:rotation = Vector3\(0, ([-\d.]+), 0\)\n)?', "".join(nodes))]
for i, m in enumerate(_big):
    key = next(k for k in SHELL if m.group(1).startswith(k)); mn, mx = bounds(CITY + key + ".gltf"); yaw = float(m.group(5) or 0); ox, oz = rot2((mn[0] + mx[0]) / 2, (mn[2] + mx[2]) / 2, yaw)
    fl = [5, 0, 3, 7, 0, 4, 2, 6, 0, 3, 5, 0, 4, 0, 2][i % 15]
    if fl: tower(m.group(2), float(m.group(3)) + ox, float(m.group(4)) + oz, yaw, key, fl, i)
CT = group("City", W); infill = 0
for (ax, az), (bx, bz), w, _ in list(roads):
    if max(abs(ax), abs(az), abs(bx), abs(bz)) > 262 or infill >= 16: continue
    ln = math.hypot(bx - ax, bz - az); ux, uz = (bx - ax) / ln, (bz - az) / ln
    t = 14.0
    while t < ln - 12 and infill < 16:
        for s in (-1, 1):
            key = ["Building_Small_1", "Building_Medium_2_001"][infill % 2]; dep = 7.5; off = w / 2 + 4.5 + dep
            px_, pz_ = ax + ux * t - uz * s * off, az + uz * t + ux * s * off
            if math.hypot(px_, pz_) > 175 or any(math.hypot(px_ - zx, pz_ - zz) < zr + 11 for zx, zz, zr in ZONE_DISCS[1:]) or math.hypot(px_, pz_) < 74: continue
            if any(math.hypot(px_ - qx, pz_ - qz) < qr + 11.5 for qx, qz, qr in PLACED) or any(TR.seg1(px_, pz_, a, b) < ww / 2 + 10.5 for a, b, ww, _m in roads if (a, b) != ((ax, az), (bx, bz))): continue
            if TR.line1(px_, pz_, TR.GAULA) < 24: continue
            yaw = math.atan2(ax + ux * t - px_, az + uz * t - pz_); g_ = growth(CT, "haldwani", 0 if infill < 9 else 2 if infill < 13 else 3)
            building(g_, CITY + key + ".gltf", px_, pz_, yaw); tower(g_, px_, pz_, yaw, key, [2, 4, 0, 3][infill % 4], infill); PLACED.append((px_, pz_, 9)); infill += 1
        t += 21
print("new city blocks:", infill)
for (parent, wall), pts in FACADES.items(): since(3, scatter)(parent, CITY + wall + ".gltf", pts, reach=420)

# the look of each age, in every quarter: lanterns and carts early, wires and water tanks, then neon and sky pylons
for tid, (mx_, mz_) in MARKETS.items():
    par = {"haldwani": D, "kathgodam": U, "kusumkhera": V, "mandi": Q, "bhotia": N, "gaulapar": F_, "fatehpur": H_, "nainital": NT, "bhimtal": BT, "kaladhungi": KL, "motahaldu": MH_, "lalkuan": LK, "pantnagar": PN, "chorgalia": CG}[tid]
    g0 = growth(par, tid, 0, (0, 1)); g2 = growth(par, tid, 0, (3, 9)); g3 = growth(par, tid, 0, (5, 9))
    for s in (-1, 1): place(g0, FP + "Torch_Metal.gltf", mx_ + s * 3.4, mz_, 0, y=1.5, scale=1.6); box(g0, "Post", mx_ + s * 3.4, 0.8, mz_, 0.14, 1.6, 0.14, "m_wood", collide=False)
    for s in (-1, 1): box(g2, "Mast", mx_ + s * 4.2, 3.2, mz_, 0.12, 6.4, 0.12, "m_iron", collide=False)
    box(g2, "Wire", mx_, 6.3, mz_, 8.4, 0.04, 0.04, "m_iron", collide=False); box(g2, "Strip", mx_, 6.05, mz_, 7.6, 0.12, 0.12, "m_lamp", collide=False)
    cyl(g3, "Pylon", mx_ - 5.2, 0, mz_, 0.5, 0.18, 11.0, "m_plate"); box(g3, "PylonRing", mx_ - 5.2, 9.0, mz_, 2.2, 0.16, 2.2, "m_neon", 0.78, collide=False)

# ---------------------------------------------------------------- deposits: resource fields where the land has them
_blk = [(a, b, w) for a, b, w, _ in roads]
def taken(px_, pz_, pad=0.0):
    return any(math.hypot(px_ - zx, pz_ - zz) < zr + pad for zx, zz, zr in ZONE_DISCS) or any(TR.seg1(px_, pz_, a, b) < w / 2 + 2 + pad for a, b, w in _blk)
DEPOSITS = TR.deposits(taken, HMAP)
KIND = {"stone": "rock", "limestone": "limestone", "iron_ore": "iron_vein", "copper_ore": "copper_vein", "silver_ore": "silver_vein", "gold_ore": "gold_vein", "crystal": "crystal_vein", "wood": "sal_tree", "herbs": "herb_patch",
        "berries": "berry_bush", "mushroom": "mushroom", "wheat": "wheat", "rice": "paddy", "sugarcane": "cane", "vegetables": "vegetables", "mango": "mango_tree", "litchi": "litchi_tree", "apple": "apple_tree", "fish": "fish_trap"}
FIELDS = group("Fields", W); _st = random.getstate(); random.seed(414)
def node_points(d):
    n = max(2, min(9, round(1.5 + 1.1 * math.log1p(d["size"] if d["origin"] == "vein" else d["size"] * 1.3)))); big = KIND[d["kind"]] in ("sal_tree", "mango_tree", "litchi_tree", "apple_tree")
    r = (9 if big else 6.5) if d["origin"] != "placer" else 4; gap = 5.0 if big else 2.6; pts, tr = [], 0
    while len(pts) < n and tr < 200:
        tr += 1; a = random.random() * math.tau; q = r * math.sqrt(random.random()); u, v = d["x"] + math.cos(a) * q, d["z"] + math.sin(a) * q
        if all(math.hypot(u - i, v - j) > gap for i, j in pts) and not taken(u, v, 0.5): pts.append((u, v))
    return pts
for d in DEPOSITS:
    pts = node_points(d); d["nodes"] = len(pts)
    if pts: field(FIELDS, KIND[d["kind"]], pts); PLACED.extend((u, v, 1.5) for u, v in pts)
# the farm's own harvest: pickable spots along the field edges
field(FARM, "wheat", [(fx - 26, fz + 4.6), (fx - 21, fz + 4.8), (fx - 16, fz + 4.6)]); field(FARM, "paddy", [(fx - 4, fz + 4.8), (fx + 1, fz + 4.7)]); field(FARM, "cane", [(fx + 12, fz + 4.6), (fx + 17, fz + 4.8)])
field(FARM, "mango_tree", [(fx - 30, fz - 14), (fx - 30, fz - 20)]); field(FARM, "vegetables", [(fx + 11, fz - 20), (fx + 11, fz - 15), (fx + 11, fz - 11)])
random.setstate(_st)

# ---------------------------------------------------------------- forest where the forest is, crops on the plain, boulders in the river bed
FR = group("Forest", W); by = {}
_gz, _gx = np.gradient(HMAP, TR.CELL); _steep = np.hypot(_gx, _gz)
def sow(n, weight, models, scale, gap=2.7, pad=1.0, lim=0.8, bed=2.0):
    w = np.where((np.maximum(np.abs(TR.X), np.abs(TR.Z)) < WORLD + 22) & (np.maximum(np.abs(TR.X), np.abs(TR.Z)) > 276) & (_steep < lim) & (TR.D_BED > bed), np.clip(weight, 0, None), 0); c = np.cumsum(w); done = tr = 0
    while done < n and tr < n * 14:
        tr += 1; k = min(int(np.searchsorted(c, deco.random() * c[-1])), TR.N ** 2 - 1); u, v = float(TR.X.flat[k]) + deco.uniform(-2, 2), float(TR.Z.flat[k]) + deco.uniform(-2, 2)
        key = (int(u // 6), int(v // 6))
        if any(math.hypot(u - a, v - b) < gap + r for i in (-1, 0, 1) for j in (-1, 0, 1) for a, b, r in GRID.get((key[0] + i, key[1] + j), ())) or taken(u, v, pad): continue
        GRID.setdefault(key, []).append((u, v, 0.4)); m = deco.choice(models); by.setdefault(m, []).append((u, ground(u, v) - 0.08, v, deco.random() * 6.28, round(deco.uniform(*scale), 2))); done += 1
GRID = {}
for u, v, r in PLACED: GRID.setdefault((int(u // 6), int(v // 6)), []).append((u, v, r))
hi = TR.smooth(8, 18, HMAP)
sow(1500, TR.FOREST * (1 - hi), ["CommonTree_1", "CommonTree_2", "CommonTree_3", "CommonTree_5"], (1.1, 1.8))              # sal on the plain
sow(1150, (0.25 + TR.FOREST) * hi, ["Pine_1", "Pine_2", "Pine_4", "Pine_5"], (1.0, 1.9), lim=1.3)                         # pine and oak in the hills
sow(220, (1 - TR.FOREST) * (1 - hi), ["CommonTree_4", "CommonTree_1"], (0.8, 1.3))
trees = dict(by); by = {}
sow(150, np.exp(-(np.abs(TR.D_RIVER["Gaula"] - 12) / 6) ** 2) + 0.7 * np.exp(-(TR.D_RIVER["Sukhi"] / 7) ** 2) + 0.7 * np.exp(-(TR.D_RIVER["Nihal"] / 7) ** 2), ["Rock_Medium_1", "Rock_Medium_2", "Rock_Medium_3"], (0.35, 1.5), gap=1.2, bed=-30)
sow(90, hi * (0.4 + _steep), ["Rock_Medium_1", "Rock_Medium_3"], (0.8, 2.4), lim=1.6); rocks = dict(by); by = {}
sow(700, 0.4 + TR.FOREST, ["Bush_Common", "Fern_1", "Plant_1_Big", "Bush_Common_Flowers"], (0.7, 1.4), gap=1.4, lim=1.1); shrubs = dict(by); by = {}
sow(700, (1 - TR.FOREST) * TR.SPRINGS * (HMAP < 0.1), ["Grass_Wispy_Tall"], (0.6, 0.9), gap=0.7); crops_ = dict(by)
for m, pts in trees.items(): scatter(FR, NAT + m + ".gltf", pts, (0.75, 4, 0.75), 230)
for m, pts in rocks.items(): scatter(FR, NAT + m + ".gltf", pts, (1.5, 1.3, 1.5), 150)
for m, pts in shrubs.items(): scatter(FR, NAT + m + ".gltf", pts, None, 90, shadows=False)
for m, pts in crops_.items(): scatter(FR, NAT + m + ".gltf", pts, None, 100, tint=(2.2, 1.8, 0.8), shadows=False)

# creatures of the wild, by habitat
WD = group("Wildlife", W)
for (u, v), nm, mdl, sc, hp in [((-150, -300), "Ridge Yeti", BG + "Yeti.gltf", 0.62, 260), ((20, -330), "Oak Hywirl", MON + "Flying/glTF/Hywirl.gltf", 0.55, 220), ((250, -380), "Ridge Dragon", MON + "Flying/glTF/Dragon.gltf", 0.65, 340), ((330, -310), "Limestone Goleling", MON + "Flying/glTF/Goleling.gltf", 0.62, 280),
                                ((-430, 40), "Tanda Tribal", BG + "Tribal.gltf", 0.62, 200), ((-300, 90), "Tanda Monkroose", BG + "Monkroose.gltf", 0.6, 190), ((-300, 250), "Forest Mushnub", B + "Mushnub.gltf", 0.55, 150), ((-180, 400), "Cane Cactoro", B + "Cactoro.gltf", 0.55, 170),
                                ((80, 330), "Riverbed Dino", BG + "Dino.gltf", 0.62, 230), ((95, 500), "Paddy Glub", MON + "Flying/glTF/Glub.gltf", 0.55, 160), ((260, 520), "Terai Frog", BG + "Frog.gltf", 0.6, 180), ((300, 380), "Terai Squidle", MON + "Flying/glTF/Squidle.gltf", 0.55, 190),
                                ((470, 330), "Elephant-grass Cactoro", BG + "Cactoro.gltf", 0.6, 230), ((330, 60), "Dry-river Pigeon", B + "Pigeon.gltf", 0.5, 120), ((470, 20), "Nandhaur Demon", MON + "Flying/glTF/Demon.gltf", 0.6, 300), ((-470, -280), "Foundry Demon", BG + "BlueDemon.gltf", 0.62, 280),
                                ((-380, 330), "Spring Squidle", MON + "Flying/glTF/Squidle_Evolved.gltf" if os.path.exists(os.path.join(P, MON + "Flying/glTF/Squidle_Evolved.gltf")) else MON + "Flying/glTF/Squidle.gltf", 0.55, 190), ((-450, 420), "Reed Alpaking", MON + "Flying/glTF/Alpaking_Evolved.gltf", 0.6, 210)]:
    if taken(u, v, 1): u += 14
    monster(WD, nm, u, v, mdl, sc, hp, wander=8, y=ground(u, v))
for d, item in [((-300, -400), 90), ((180, -430), 100), ((-440, 210), 60), ((300, 470), 70), ((500, 60), 80)]: chest(WD, d[0], d[1], deco.random() * 6, coins=item, xp=35, y=ground(*d) + 0.02)

# ---------------------------------------------------------------- what the simulation needs to know: data/world.json
ring = lambda cx, cz, rx, rz, n=10, a0=0.0: [[round(cx + math.cos(a0 + k / n * math.tau) * rx, 1), round(cz + math.sin(a0 + k / n * math.tau) * rz, 1)] for k in range(n)]
T_ = lambda k: TR.TOWNS[k][1:3]
WALKS = {"haldwani": [[18, 18], [18, -18], [-18, -18], [-18, 18]], "kathgodam": [[UX - 42, UZ + 3.6], [UX + 42, UZ + 3.6], [UX + 42, UZ - 3.6], [UX - 42, UZ - 3.6]], "kusumkhera": [[VX + 2, VZ + 8], [VX + 2, VZ - 8], [VX - 3, VZ - 8], [VX - 3, VZ + 8]],
         "mandi": [[QX + 2.6, QZ - 14], [QX + 2.6, QZ + 14], [QX + 0.4, QZ + 14], [QX + 0.4, QZ - 14]], "bhotia": ring(NX, NZ, 5.5, 5.5), "gaulapar": ring(RX, RZ, 8, 8), "fatehpur": ring(HX, HZ, 8.5, 8.5),
         "nainital": ring(*T_("nainital"), 20, 28, 16), "bhimtal": ring(*T_("bhimtal"), 24, 19, 16), "kaladhungi": ring(*T_("kaladhungi"), 10, 9), "motahaldu": [[fx + 2, fz - 1.5], [fx + 24, fz - 2.5], [fx + 38, fz - 2.5], [fx + 24, fz - 4], [fx - 6, fz - 2.5]],
         "lalkuan": [[-21, 415], [-21, 495], [-26, 460], [-46, 458], [-26, 452]], "pantnagar": ring(-212, 500, 9.5, 9.5), "chorgalia": ring(*T_("chorgalia"), 9, 9)}
OLD = {"haldwani": ("Haldwani", 0, 0, 56, "The mandi city of the foothills: the hills sell here and the plains buy."), "kathgodam": ("Kathgodam", UX, UZ, 50, "The last railway station. Its name means timber depot."), "kusumkhera": ("Kusumkhera", VX, VZ, 30, "Orchards and homes west of the city."),
       "mandi": ("Purani Mandi", QX, QZ, 26, "The old grain market."), "bhotia": ("Bhotia Bazaar", NX, NZ, 26, "Hill traders bring salt and wool over the passes."), "gaulapar": ("Gaulapar", RX, RZ, 34, "Across the river: power and machines."), "fatehpur": ("Fatehpur", HX, HZ, 36, "A hamlet the forest is taking back.")}
_all = {k: v for k, v in OLD.items()}; _all.update({k: (t[0], t[1], t[2], t[3], t[5]) for k, t in TR.TOWNS.items()})
# homes: free 7 x 6 m lots in and around every town, front side facing the middle (scripts/sim/homes.gd hands them out)
_grid = {}
for px_, pz_, r_ in PLACED: _grid.setdefault((int(px_ // 8), int(pz_ // 8)), []).append((px_, pz_, r_))
def lot_free(x, z, yaw, ty):
    """The yard is 7 x 6 m round (x, z), its house stands 3 m behind it."""
    for lx, lz, need in ((0, 0.6, 3.6), (0, -3.0, 3.0), (-2.2, -2.6, 2.0), (2.2, -2.6, 2.0)):
        ox, oz = rot2(lx, lz, yaw); u, v = x + ox, z + oz
        if any(math.hypot(u - a, v - b) < need + (min(r_, 9.0) if r_ > 1.6 else r_ * 0.5) for i in range(-2, 3) for j in range(-2, 3) for a, b, r_ in _grid.get((int(u // 8) + i, int(v // 8) + j), ())): return False
        if any(TR.seg1(u, v, a, b) < w / 2 + need for a, b, w in _blk): return False
    if TR.line1(x, z, TR.GAULA) < 30: return False
    for lx in (-3.6, 0, 3.6):
        for lz in (-4.6, -1.5, 1, 3.4):
            ox, oz = rot2(lx, lz, yaw); q = tuple(int(c) for c in px(x + ox, z + oz))
            if abs(ground(x + ox, z + oz) - ty) > 0.12 or any(paint[c].getpixel(q) > 40 for c in "RGB"): return False
    return True
PLOTS = {}; _st = random.getstate(); random.seed(77)
for k, t in _all.items():
    ty = TR.TOWNS[k][4] if k in TR.TOWNS else 0; lots = []; want = 22 if k == "haldwani" else 13
    cands = [(random.uniform(9, t[3] + (40 if k == "haldwani" else 24)), random.random() * math.tau) for _ in range(5000)]
    for r_, a in sorted(cands):
        x, z = t[1] + math.cos(a) * r_, t[2] + math.sin(a) * r_
        if len(lots) >= want: break
        if any(math.hypot(x - u, z - v) < 10.6 for u, v, _ in lots) or any(math.hypot(x - u, z - v) < 5 for u, v in WALKS[k]) or math.hypot(x - MARKETS[k][0], z - MARKETS[k][1]) < 8 or not lot_free(x, z, math.atan2(t[1] - x, t[2] - z), ty): continue
        lots.append((x, z, math.atan2(t[1] - x, t[2] - z)))
    PLOTS[k] = [[round(x, 1), round(z, 1), round(y, 2)] for x, z, y in lots]
    for x, z, y in lots:
        for lx, lz, sx, sz, v_ in ((0, 0.6, 5.8, 4.0, 150), (-0.35, 1.2, 1.3, 6.0, 230)): ox, oz = rot2(lx, lz, y); paint_rect("R", x + ox, z + oz, sx, sz, y, v_)
random.setstate(_st)
print("home plots:", {k: len(v) for k, v in PLOTS.items()})
ERAS.setdefault(1, []).extend(f"{LAND}/{nm}" for t in nodes for nm in re.findall(r'\[node name="((?:Rail|Sleeper)\d*)" type="[^"]+" parent="' + LAND + '"', t))
json.dump({"_doc": "Written by tools/gen_world.py. Towns with what their surroundings can give (0..1), and every deposit on the map.",
           "towns": {k: {"name": t[0], "pos": [t[1], t[2]], "r": t[3], "y": TR.TOWNS[k][4] if k in TR.TOWNS else 0, "why": t[4], "market": [round(v, 1) for v in MARKETS[k]], "walk": WALKS[k], "plots": PLOTS[k], "land": TR.endowment(t[1], t[2])} for k, t in _all.items()},
           "roads": [[k, m] for k, m in [("haldwani", "kathgodam"), ("haldwani", "kusumkhera"), ("haldwani", "mandi"), ("haldwani", "bhotia"), ("haldwani", "gaulapar"), ("haldwani", "motahaldu"), ("kusumkhera", "mandi"), ("kusumkhera", "fatehpur"), ("fatehpur", "kaladhungi"), ("fatehpur", "kathgodam"), ("kathgodam", "bhotia"),
                                            ("kathgodam", "nainital"), ("kathgodam", "bhimtal"), ("bhimtal", "nainital"), ("motahaldu", "lalkuan"), ("motahaldu", "kaladhungi"), ("lalkuan", "pantnagar"), ("lalkuan", "chorgalia"), ("gaulapar", "chorgalia"), ("kathgodam", "gaulapar"), ("mandi", "motahaldu")]],
           "eras": {str(k): v for k, v in ERAS.items()}, "deposits": DEPOSITS}, open(os.path.join(P, "data/world.json"), "w"), indent=0)
TR.picture(os.path.join(P, "assets/generated/atlas.png"), HMAP, [(p, w) for p, w in NEW_ROADS] + [([a, b], w) for a, b, w, _ in roads if max(map(abs, (*a, *b))) <= 262])
# rain, river gravel and height for the ground and grass shaders
_wet = np.clip(TR.RAIN * 0.8 + TR.SPRINGS * 0.35, 0, 1); _gravel = np.clip(TR.smooth(3, -2, TR.D_BED), 0, 1)
Image.fromarray(np.stack([(_wet * 255), (_gravel * 255), np.clip(HMAP * 4, 0, 255), TR.FOREST * 255], -1).astype(np.uint8), "RGBA").save(os.path.join(P, "assets/generated/land.png"))
print("deposits:", len(DEPOSITS), "trees:", sum(map(len, trees.values())))

# the people of the simulation who are out in the street, for scripts/residents.gd
def _res(k, paths, typ="PackedScene"): return f"{k} = Array[{typ}]([" + ", ".join(f'ExtResource("{ext_id(p, typ)}")' for p in paths) + "])\n"
nodes.append(f'[node name="Residents" type="Node3D" parent="{W}"]\nscript = ExtResource("{ext_id("scripts/residents.gd", "Script")}")\nrig = ExtResource("{ext_id(UAL)}")\n'
             + _res("men", [MH, MP, OUT + "Male_Ranger.gltf"]) + _res("women", [FH, FPZ, OUT + "Female_Ranger.gltf"]) + _res("hair_m", [CHR + "Hair_SimpleParted.gltf", CHR + "Hair_Buzzed.gltf", CHR + "Hair_Beard.gltf"])
             + _res("hair_f", [CHR + "Hair_Long.gltf", CHR + "Hair_Buns.gltf", CHR + "Hair_BuzzedFemale.gltf"]) + _res("cloth_m", [P2, R3], "Texture2D") + _res("cloth_f", [P2, R3], "Texture2D"))
# every model people can own, for scripts/yards.gd
_assets = {k: v for k, v in json.load(open(os.path.join(P, "data/assets.json"), encoding="utf8")).items() if k != "_doc"}
nodes.append(f'[node name="Homes" type="Node3D" parent="{W}"]\nscript = ExtResource("{ext_id("scripts/yards.gd", "Script")}")\nids = PackedStringArray({", ".join(chr(34) + k + chr(34) for k in _assets)})\n'
             + "models = Array[PackedScene]([" + ", ".join(f'ExtResource("{ext_id(v["path"])}")' for v in _assets.values()) + "])\n")
