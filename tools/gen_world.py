"""Generates scenes/arena.tscn: a multi-zone world.
   Downtown (hub) · Training Grounds (N) · Oakvale Village (W) · Wild Grove (E) · Research Lab (S)
   + hybrid districts on the diagonals: Ivy Ruins (NW) · Neon Bazaar (NE) · Old Quarter (SW) · Skyport (SE)
   + outer lands: Uptown (N) · Abbey Hollow (NW) · Mirror Lake (W) · Stonefields (S) · Reactor Flats (E)
   Non-linear: spokes from the hub, a ring road through every zone, diagonal alleys and an outer loop road.
   Ground colours are painted into assets/generated/splat.png (shaders/ground.gdshader), not separate planes.
   Every building is enterable: walls with a door gap, doors that open, furniture, city lofts with a staircase.
   Run:  python3 tools/gen_world.py <project_dir>
   Edit the zone sections below and re-run instead of hand-placing nodes."""
import sys, json, math, random, struct, os, re, zlib, base64
import numpy as np
from PIL import Image, ImageDraw, ImageFilter
P = sys.argv[1]
sys.path.insert(0, os.path.join(P, "tools"))
import terrain as TR
random.seed(7)
deco = random.Random(21)        # for everything added later: keeps the original layout (and save paths) stable
WORLD = 570                     # half-size of the walkable square (must match terrain.py)
OLD_WORLD = 270                 # half-size of the original map; its layout and random streams must not change

A = "assets/"
CITY = A + "city/Exports/glTF (Godot)/"
MED  = A + "medieval-village/Medieval Village MegaKit[Standard]/glTF/"
NAT  = A + "stylized-nature/glTF/"
FP   = A + "fantasy-props/Exports/glTF/"
SCI  = A + "modular-sci-fi/Modular SciFi MegaKit[Standard]/glTF/"
MON  = A + "monsters/"
CHR  = A + "characters/"
OUT  = A + "outfits/"
UAL  = A + "animations/Universal Animation Library[Standard]/Unreal-Godot/UAL1_Standard.glb"

# ---------------------------------------------------------------- helpers
_bcache = {}
def bounds(rel):
    if rel in _bcache: return _bcache[rel]
    p = os.path.join(P, rel)
    if p.endswith(".glb"):
        b = open(p, "rb").read(); n = struct.unpack("<I", b[12:16])[0]; d = json.loads(b[20:20+n])
    else:
        d = json.load(open(p))
    mn = [1e9]*3; mx = [-1e9]*3; sc = {}
    for nd in d.get("nodes", []):
        if "mesh" in nd: sc[nd["mesh"]] = nd.get("scale", [1, 1, 1])
    for mi, m in enumerate(d.get("meshes", [])):
        s = sc.get(mi, [1, 1, 1])
        for pr in m["primitives"]:
            a = d["accessors"][pr["attributes"]["POSITION"]]
            for i in range(3):
                mn[i] = min(mn[i], a["min"][i]*s[i]); mx[i] = max(mx[i], a["max"][i]*s[i])
    _bcache[rel] = (mn, mx); return mn, mx

ext, subs, nodes = [], [], []
_ext, _subs = {}, set()
def ext_id(rel, typ="PackedScene"):
    if rel not in _ext: _ext[rel] = f"e{len(ext)}"; ext.append((_ext[rel], rel, typ))
    return _ext[rel]
def sub(sid, body):
    if sid not in _subs: _subs.add(sid); subs.append((sid, body))
    return sid
f3 = lambda v: f"Vector3({v[0]:.3f}, {v[1]:.3f}, {v[2]:.3f})"
def rot2(x, z, yaw):   # rotate local xz by yaw (Godot Y rotation)
    return (x*math.cos(yaw) + z*math.sin(yaw), -x*math.sin(yaw) + z*math.cos(yaw))

BASE_Y = {}                     # town group -> height of its plateau
def base_y(parent):
    return next((y for g, y in BASE_Y.items() if parent == g or parent.startswith(g + "/")), 0.0)
PLACED = []                     # (x, z, radius) of everything put down, for finding free lots
_names = {}
def uname(base):
    _names[base] = _names.get(base, 0) + 1
    return f"{base}{_names[base]}"

def group(name, parent="."):
    nodes.append(f'[node name="{name}" type="Node3D" parent="{parent}"]\n')
    return name if parent == "." else f"{parent}/{name}"

def place(parent, rel, x, z, yaw=0.0, y=0.0, scale=1.0, collide=None, name=None):
    """collide: None | 'box' (model bounds) | (sx,sy,sz,cx,cy,cz) custom local box"""
    nm = name or uname(os.path.basename(rel).split(".")[0])
    if y < 2: PLACED.append((x, z, 1.0))
    s = f'[node name="{nm}" parent="{parent}" instance=ExtResource("{ext_id(rel)}")]\nposition = {f3((x, y, z))}\n'
    if yaw: s += f"rotation = Vector3(0, {yaw:.5f}, 0)\n"
    if scale != 1.0: s += f"scale = Vector3({scale}, {scale}, {scale})\n"
    nodes.append(s)
    if collide:
        if collide == "box":
            mn, mx = bounds(rel)
            size = [mx[i]-mn[i] for i in range(3)]; c = [(mn[i]+mx[i])/2 for i in range(3)]
        else:
            size, c = collide[:3], collide[3:]
        sid = sub("box_" + "_".join(f"{v:.2f}" for v in size).replace(".", "p").replace("-", "m"),
                  f'[sub_resource type="BoxShape3D" id="ID"]\nsize = {f3(size)}\n')
        nodes.append(f'[node name="Col" type="StaticBody3D" parent="{parent}/{nm}"]\n\n'
                     f'[node name="S" type="CollisionShape3D" parent="{parent}/{nm}/Col"]\nposition = {f3(c)}\nshape = SubResource("{sid}")\n')
    return f"{parent}/{nm}"

# ---- ground painting: (channel, draw function) into the splat map; later paint covers earlier paint
SPLAT, SPLAT_M = 3072, 1200.0     # pixels, metres
PAINT = {"m_road": "R", "m_dirt": "R", "m_cobble": "G", "m_asphalt": "B", "m_street": "B", "m_grove": "A", "m_moss": "A"}
paint = {c: Image.new("L", (SPLAT, SPLAT), 0) for c in "RGBA"}
def px(x, z): return ((x / SPLAT_M + 0.5) * SPLAT, (z / SPLAT_M + 0.5) * SPLAT)
def paint_poly(ch, pts, value=255):
    pts = [px(x, z) for x, z in pts]
    for c in ("RGB" if ch != "A" else "A"):
        ImageDraw.Draw(paint[c]).polygon(pts, fill=value if c == ch else 0)
def paint_disc(ch, x, z, rx, rz=None, value=255):
    paint_poly(ch, [(x + math.cos(a / 48 * math.tau) * rx, z + math.sin(a / 48 * math.tau) * (rz or rx)) for a in range(48)], value)
def paint_rect(ch, x, z, sx, sz, yaw=0.0, value=255):
    pts = []
    for lx, lz in ((-1, -1), (1, -1), (1, 1), (-1, 1)):
        ox, oz = rot2(lx * sx / 2, lz * sz / 2, yaw); pts.append((x + ox, z + oz))
    paint_poly(ch, pts, value)

def plane(parent, name, x, z, sx, sz, mat, y=0.0, yaw=0.0):
    """A painted area of ground."""
    if mat in PAINT: paint_rect(PAINT[mat], x, z, sx, sz, yaw)

roads = []
def road(parent, pts, width=7.0, mat="m_road"):
    """Polyline dirt road: painted on the ground; a marker per segment (group "road") feeds the minimap."""
    for (ax, az), (bx, bz) in zip(pts, pts[1:]):
        dx, dz = bx - ax, bz - az; ln = math.hypot(dx, dz)
        roads.append(((ax, az), (bx, bz), width, mat))
        nodes.append(f'[node name="{uname("Road")}" type="Node3D" parent="{parent}" groups=["road"]]\n'
                     f'position = {f3(((ax + bx) / 2, 0, (az + bz) / 2))}\nrotation = Vector3(0, {math.atan2(dx, dz):.5f}, 0)\n'
                     f'metadata/length = {ln:.2f}\nmetadata/width = {width}\n')

def box(parent, name, x, y, z, sx, sy, sz, mat, yaw=0.0, collide=True, rx=0.0):
    """A plain box (beams, rails, ceilings) with optional collision."""
    size = f3((sx, sy, sz)); key = f"{sx:.2f}_{sy:.2f}_{sz:.2f}".replace(".", "p")
    nm = uname(name)
    if mat:
        mid = sub(f"bm_{key}_{mat}", f'[sub_resource type="BoxMesh" id="ID"]\nmaterial = SubResource("{mat}")\nsize = {size}\n')
        nodes.append(f'[node name="{nm}" type="MeshInstance3D" parent="{parent}"]\nposition = {f3((x, y, z))}\n'
                     f'rotation = Vector3({rx:.5f}, {yaw:.5f}, 0)\nmesh = SubResource("{mid}")\n')
    if collide:
        solid(parent, nm + "Col", x, y, z, sx, sy, sz, yaw, rx)
    return nm

def solid(parent, nm, x, y, z, sx, sy, sz, yaw=0.0, rx=0.0, layer=1):
    """Invisible box collider."""
    sid = sub("sb_" + f"{sx:.2f}_{sy:.2f}_{sz:.2f}".replace(".", "p"), f'[sub_resource type="BoxShape3D" id="ID"]\nsize = {f3((sx, sy, sz))}\n')
    nodes.append(f'[node name="{nm}" type="StaticBody3D" parent="{parent}"]\nposition = {f3((x, y, z))}\nrotation = Vector3({rx:.5f}, {yaw:.5f}, 0)\n'
                 + (f"collision_layer = {layer}\n" if layer != 1 else "")
                 + f'\n[node name="S" type="CollisionShape3D" parent="{parent}/{nm}"]\nshape = SubResource("{sid}")\n')

def light(parent, x, y, z, col=(1, 0.72, 0.42), energy=2.0, rng=10.0):
    """Lamp light: graphics.gd keeps only the nearest few of the "lamp" group lit."""
    nodes.append(f'[node name="{uname("Light")}" type="OmniLight3D" parent="{parent}" groups=["lamp"]]\nposition = {f3((x, y, z))}\n'
                 f'light_color = Color({col[0]}, {col[1]}, {col[2]}, 1)\nlight_energy = {energy}\nlight_size = 0.15\nlight_specular = 0.35\nomni_range = {rng}\nomni_attenuation = 1.3\n')

def lamp(parent, x, z, mat="m_lamp", col=(1, 0.72, 0.42)):
    pole = sub("lamp_pole", '[sub_resource type="CylinderMesh" id="ID"]\nmaterial = SubResource("m_iron")\ntop_radius = 0.05\nbottom_radius = 0.08\nheight = 3.6\nradial_segments = 10\nrings = 1\n')
    foot = sub("lamp_foot", '[sub_resource type="CylinderMesh" id="ID"]\nmaterial = SubResource("m_iron")\ntop_radius = 0.12\nbottom_radius = 0.2\nheight = 0.35\nradial_segments = 10\nrings = 1\n')
    cap = sub("lamp_cap", '[sub_resource type="CylinderMesh" id="ID"]\nmaterial = SubResource("m_iron")\ntop_radius = 0.04\nbottom_radius = 0.26\nheight = 0.16\nradial_segments = 8\nrings = 1\n')
    head = sub("lamp_head_" + mat, f'[sub_resource type="CylinderMesh" id="ID"]\nmaterial = SubResource("{mat}")\ntop_radius = 0.2\nbottom_radius = 0.13\nheight = 0.42\nradial_segments = 8\nrings = 1\n')
    nm = uname("Lamp")
    nodes.append(f'[node name="{nm}" type="Node3D" parent="{parent}"]\nposition = {f3((x, 0, z))}\n')
    for part, mesh, y in (("Pole", pole, 1.8), ("Foot", foot, 0.17), ("Head", head, 3.8), ("Cap", cap, 4.08)):
        nodes.append(f'[node name="{part}" type="MeshInstance3D" parent="{parent}/{nm}"]\nposition = Vector3(0, {y}, 0)\nmesh = SubResource("{mesh}")\n')
    light(f"{parent}/{nm}", 0, 3.75, 0, col, 2.6, 13.0)
    solid(f"{parent}/{nm}", "Col", 0, 1.5, 0, 0.3, 3.0, 0.3)

def door(parent, rel, x, y, z, yaw, angle, opening):
    nodes.append(f'[node name="{uname("Door")}" type="Node3D" parent="{parent}"]\nposition = {f3((x, y, z))}\nrotation = Vector3(0, {yaw:.5f}, 0)\n'
                 f'script = ExtResource("{ext_id("scripts/door.gd", "Script")}")\nmodel_scene = ExtResource("{ext_id(rel)}")\n'
                 f'open_angle = {angle}\nopening = Vector3({opening}, 0, 0)\n')

def interior(parent, cx, cy, cz, hx, h, hz, yaw):
    """Furniture group of a building; scripts/interior.gd hides it when far away."""
    nm = uname("Interior")
    nodes.append(f'[node name="{nm}" type="Node3D" parent="{parent}"]\nscript = ExtResource("{ext_id("scripts/interior.gd", "Script")}")\n'
                 f'center = {f3((cx, cy + base_y(parent), cz))}\nhalf = {f3((hx, h, hz))}\nyaw = {yaw:.5f}\n')
    return f"{parent}/{nm}"

def furnish(parent, cx, cy, cz, yaw, items):
    """items = [(model path, lx, ly, lz, lyaw, collide)] in the building's local frame."""
    for rel, lx, ly, lz, lyaw, col in items:
        ox, oz = rot2(lx, lz, yaw)
        place(parent, rel, cx + ox, cz + oz, yaw + lyaw, y=cy + ly, collide=col)

def chest(parent, x, z, yaw=0.0, coins=40, xp=15, item="", y=0.02):
    nm = uname("Chest")
    nodes.append(f'[node name="{nm}" type="Node3D" parent="{parent}"]\nposition = {f3((x, y, z))}\n'
                 + (f"rotation = Vector3(0, {yaw:.5f}, 0)\n" if yaw else "")
                 + f'script = ExtResource("{ext_id("scripts/chest.gd", "Script")}")\ncoins = {coins}\nxp = {xp}\n'
                 + (f'item = "{item}"\n' if item else "")
                 + f'model_scene = ExtResource("{ext_id(FP + "Chest_Wood.gltf")}")\n')
    sid = sub("box_chest", '[sub_resource type="BoxShape3D" id="ID"]\nsize = Vector3(1.3, 0.8, 0.8)\n')
    nodes.append(f'[node name="Col" type="StaticBody3D" parent="{parent}/{nm}"]\n\n'
                 f'[node name="S" type="CollisionShape3D" parent="{parent}/{nm}/Col"]\nposition = Vector3(0, 0.4, 0)\nshape = SubResource("{sid}")\n')

def npc(parent, name, x, z, yaw, parts, tex=None, hair=(0.3, 0.2, 0.12), stock=(), max_price=0, greeting="Welcome!"):
    """Shopkeeper on the UAL rig dressed with character/outfit glTFs (see scripts/npc.gd)."""
    nm = name.split()[-1]
    ps = ", ".join(f'ExtResource("{ext_id(p)}")' for p in parts)
    s = (f'[node name="{nm}" type="Node3D" parent="{parent}"]\nposition = Vector3({x:.2f}, 0.03, {z:.2f})\n'
         f'rotation = Vector3(0, {yaw:.5f}, 0)\nscript = ExtResource("{ext_id("scripts/npc.gd", "Script")}")\n'
         f'display_name = "{name}"\nmodel_scene = ExtResource("{ext_id(UAL)}")\nparts = Array[PackedScene]([{ps}])\n'
         f'hair_color = Color({hair[0]}, {hair[1]}, {hair[2]}, 1)\ngreeting = "{greeting}"\nmax_price = {max_price}\n')
    if tex: s += f'outfit_tex = ExtResource("{ext_id(tex, "Texture2D")}")\n'
    if stock: s += "stock = Array[String]([%s])\n" % ", ".join(f'"{x}"' for x in stock)
    nodes.append(s)
    cap = sub("npc_cap", '[sub_resource type="CapsuleShape3D" id="ID"]\nradius = 0.4\nheight = 1.8\n')
    nodes.append(f'[node name="Col" type="StaticBody3D" parent="{parent}/{nm}"]\n\n[node name="S" type="CollisionShape3D" parent="{parent}/{nm}/Col"]\n'
                 f'position = Vector3(0, 0.9, 0)\nshape = SubResource("{cap}")\n')

def sign(parent, text, x, z, y=7.0):
    nodes.append(f'[node name="{uname("Sign")}" type="Label3D" parent="{parent}"]\nposition = {f3((x, y, z))}\n'
                 f'billboard = 1\ntext = "{text}"\nfont_size = 160\noutline_size = 36\nmodulate = Color(1, 0.95, 0.8, 1)\n')

monsters = []
MON_Y = {}
ZONE_LEVEL = {"Lake": 3, "Hollow": 5, "Stonefields": 6, "Uptown": 7, "Reactor": 8, "Quarry": 2, "Village": 1, "Downtown": 2, "Training": 3, "Quarter": 3, "Bazaar": 4, "Grove": 4, "Lab": 5,
              "Ruins": 5, "Skyport": 6,
              "Nainital": 7, "Bhimtal": 6, "Kaladhungi": 4, "Farm": 2, "Lalkuan": 5, "Pantnagar": 4, "Chorgalia": 6, "Wildlife": 7}       # wild creature level (a befriended one starts at this level)
ZONE_HOSTILE = {"Lake": False, "Hollow": True, "Stonefields": True, "Uptown": True, "Reactor": True, "Quarry": False, "Downtown": True, "Village": False, "Training": False, "Grove": True, "Lab": True,
                "Ruins": True, "Bazaar": False, "Quarter": False, "Skyport": True,
                "Nainital": False, "Bhimtal": False, "Kaladhungi": False, "Farm": False, "Lalkuan": False, "Pantnagar": False, "Chorgalia": False, "Wildlife": True}
def monster(parent, name, x, z, model=None, scale=1.0, hp=80, height=None, radius=0.5,
            wander=6.0, speed=2.0, boss=False, color=(0.85, 0.2, 0.2), aggressive=None, alpha="", y=0.0):
    if model and height is None:
        mn, mx = bounds(model); height = max(mx[1], 1.0) * scale
    if aggressive is None:
        aggressive = ZONE_HOSTILE.get(parent.split("/")[-1], True)
    MON_Y[(name, round(x, 2))] = y
    monsters.append((parent, name, x, z, model, scale, hp, height or 2.0, radius, wander, speed, boss, color, aggressive, alpha))

def emit_monsters():
    out = ""
    for parent, nm, x, z, model, scale, hp, h, r, w, spd, boss, c, aggr, alpha in monsters:
        node = uname(nm.replace(" ", ""))
        out += f'[node name="{node}" type="CharacterBody3D" parent="{parent}"]\nposition = Vector3({x:.2f}, {MON_Y[(nm, round(x, 2))] + 0.05:.2f}, {z:.2f})\n'
        out += f'script = ExtResource("{ext_id("scripts/enemy.gd", "Script")}")\ndisplay_name = "{nm}"\nmax_hp = {hp}\n'
        out += f'height = {h:.2f}\nradius = {r:.2f}\nwander_radius = {w}\nmove_speed = {spd}\n'
        if model: out += f'model_scene = ExtResource("{ext_id(model)}")\nmodel_scale = {scale}\n'
        else: out += f'color = Color({c[0]}, {c[1]}, {c[2]}, 1)\n'
        if boss: out += "is_boss = true\nrespawn_time = 8.0\nattack_damage = 22\nwindup_time = 1.1\nattack_cooldown = 2.4\n"
        else: out += f"attack_damage = {round(4 + hp / 25)}\n"
        if not aggr: out += "aggressive = false\n"
        if alpha: out += f'is_alpha = true\nalpha_drop = "{alpha}"\n'
        lvl = ZONE_LEVEL.get(parent.split("/")[-1], 1) + (4 if boss or alpha else 0)
        if lvl != 1: out += f"level = {lvl}\n"
        out += f'\n[node name="Mesh" type="MeshInstance3D" parent="{parent}/{node}"]\nmesh = SubResource("capsule_mesh")\n'
        out += f'\n[node name="Collision" type="CollisionShape3D" parent="{parent}/{node}"]\n\n'
    return out

# ---------------------------------------------------------------- materials
def mat(mid, color, tex=None, uv=1):
    body = f'[sub_resource type="StandardMaterial3D" id="ID"]\nalbedo_color = Color({color[0]}, {color[1]}, {color[2]}, 1)\n'
    if tex: body += f'albedo_texture = ExtResource("{ext_id(tex, "Texture2D")}")\nuv1_scale = Vector3({uv}, {uv}, 1)\n'
    sub(mid, body)
def pbr(mid, color, rough, metal=0.0, emit=None, energy=0.0):
    sub(mid, f'[sub_resource type="StandardMaterial3D" id="ID"]\nalbedo_color = Color({color[0]}, {color[1]}, {color[2]}, 1)\nroughness = {rough}\nmetallic = {metal}\n'
        + (f"emission_enabled = true\nemission = Color({emit[0]}, {emit[1]}, {emit[2]}, 1)\nemission_energy_multiplier = {energy}\n" if emit else ""))
pbr("m_iron", (0.07, 0.07, 0.08), 0.38, 0.85)
pbr("m_wood", (0.16, 0.095, 0.055), 0.7)
pbr("m_ceiling", (0.62, 0.58, 0.52), 0.92)
pbr("m_plate", (0.42, 0.44, 0.47), 0.7)
pbr("m_lamp", (1, 0.85, 0.6), 0.4, 0.0, (1, 0.66, 0.32), 3.2)
pbr("m_temple", (0.62, 0.55, 0.46), 0.85)
pbr("m_brass", (0.85, 0.6, 0.22), 0.3, 0.9)
pbr("m_saffron", (0.95, 0.42, 0.06), 0.8)
pbr("m_brickdark", (0.24, 0.13, 0.1), 0.9)
pbr("m_tank", (0.03, 0.03, 0.035), 0.5)
pbr("m_neon", (0.6, 1, 1), 0.4, 0.0, (0.25, 0.85, 1), 2.6)

W = group("World")

# ================================================================ enterable buildings
def facing(cx, cz, x, z):
    """Yaw that turns a model's +Z front toward (cx, cz)."""
    return math.atan2(cx - x, cz - z)

# shell of each city building in its own frame: inner x0..x1, depth (front is z = 0), floor height; doorway at x = 0
SHELL = {"Building_Large_2": (-9.0, 11.0, 16.0, 0.0), "Building_Medium_2_001": (-7.0, 7.0, 12.0, 0.0), "Building_Small_1": (-7.0, 5.0, 12.0, 1.0)}
LOFT, STAIR = 3.03, 4.35        # height of the loft floor, run of the staircase model
city_n = 0
doorsteps = []          # (x, z) just outside each building's door: ring() leaves them clear
# what didn't exist yet in the past: age -> paths of nodes; world_state.gd hides them in earlier ages (data/world.json "eras")
ERAS = {}
def since(age, fn):
    def go(parent, *a, **k):
        n = len(nodes); r = fn(parent, *a, **k)
        for t in nodes[n:]:
            ERAS.setdefault(age, []).extend(f"{q}/{nm}" for nm, q in re.findall(r'\[node name="([^"]+)"[^\]]*? parent="([^"]+)"', t) if q == parent)
        return r
    return go
lamp = since(1, lamp)

def building(parent, rel, x, z, yaw, theme=None, loot=None):
    """City building with its footprint centred on (x, z): real walls with a doorway, a swinging door, a furnished
       lobby, and a staircase up to a loft at the back. Themes: cafe, library, workshop, office."""
    global city_n
    key = os.path.basename(rel)[:-5]; x0, x1, dep, fl = SHELL[key]
    mn, mx = bounds(rel); ox, oz = rot2((mn[0] + mx[0]) / 2, (mn[2] + mx[2]) / 2, yaw)
    bx, bz = x - ox, z - oz                                  # world position of the model origin
    at = lambda lx, lz: tuple(a + b for a, b in zip((bx, bz), rot2(lx, lz, yaw)))
    g = place(parent, rel, bx, bz, yaw, y=0.04)                # floor just above the ground
    paint_rect("B", *at((x0 + x1) / 2, -dep / 2 + 0.8), x1 - x0 + 2.2, dep + 3.2, yaw)
    H = mx[1]; W_ = x1 - x0; cx = (x0 + x1) / 2
    # collision, in the model's frame
    wall = lambda n, lx, ly, lz, sx, sy, sz, rx=0.0: solid(g, n, lx, ly, lz, sx, sy, sz, 0.0, rx)
    wall("WL", x0 - 0.15, H / 2, -dep / 2, 0.5, H, dep); wall("WR", x1 + 0.15, H / 2, -dep / 2, 0.5, H, dep)
    wall("WB", cx, H / 2, -dep - 0.05, W_, H, 0.5)
    gap = 0.8
    wall("WF1", (x0 - gap) / 2, H / 2, 0.0, -gap - x0, H, 0.5); wall("WF2", (x1 + gap) / 2, H / 2, 0.0, x1 - gap, H, 0.5)
    wall("WF3", 0, (fl + 2.7 + H) / 2, 0.0, 2 * gap, H - fl - 2.7, 0.5)
    if fl:
        wall("Floor", cx, fl / 2, -dep / 2, W_, fl, dep)
        a = math.atan2(fl, 2.3); ln = math.hypot(fl, 2.3)
        wall("Steps", 0, fl / 2 - 0.1 * math.cos(a), 1.15 - 0.1 * math.sin(a), 1.9, 0.2, ln, a)
    edge = -dep / 2 - 0.5                                    # front edge of the loft
    ld = dep + edge                                          # depth of the loft
    wall("Loft", cx, fl + LOFT - 0.1, edge - ld / 2, W_, 0.2, ld)
    run = STAIR + 0.35; a = math.atan2(LOFT, run); ln = math.hypot(LOFT, run); sx = x0 + 1.15
    wall("Stairs", sx, fl + LOFT / 2 - 0.1 * math.cos(a), edge + run / 2 - 0.1 * math.sin(a), 1.8, 0.2, ln, a)
    # interior
    ix, iz = at(cx, -dep / 2)
    fl += 0.04
    I_ = interior(parent, ix, fl, iz, W_ / 2, 7.0, dep / 2, yaw)
    put = lambda items: furnish(I_, bx, fl, bz, yaw, items)
    doorsteps.append(at(0, 1.6)); doorsteps.append(at(0, 4.0))
    wx, wz = at(0.52, -0.1); door(I_, CITY + "Door_1.gltf", wx, fl, wz, yaw, -1.75, -0.5)
    wx, wz = at(cx, -dep / 2); box(I_, "Ceiling", wx, fl + 6.6, wz, W_, 0.2, dep, "m_ceiling", yaw)
    wx, wz = at(cx, edge - ld / 2); box(I_, "LoftFloor", wx, fl + LOFT - 0.1, wz, W_, 0.19, ld, "m_wood", yaw, collide=False)
    put([(MED + "Stair_Interior_Solid.gltf", sx, 0, edge + STAIR, 0, None)])
    nx = int(W_ // 2)
    put([(MED + "Floor_WoodDark.gltf", x0 + 1 + 2 * i, LOFT + 0.01, edge - 1 - 2 * j, 0, None) for i in range(nx) for j in range(int(ld // 2))])
    rl = W_ - 2.2; wx, wz = at(x0 + 2.2 + rl / 2, edge - 0.08)
    box(I_, "Rail", wx, fl + LOFT + 1.0, wz, rl, 0.07, 0.07, "m_iron", yaw, collide=False)
    solid(I_, uname("RailCol"), wx, fl + LOFT + 0.5, wz, rl, 1.0, 0.1, yaw)
    for i in range(int(rl) + 1):
        wx, wz = at(x0 + 2.2 + i * rl / int(rl), edge - 0.08); box(I_, "Post", wx, fl + LOFT + 0.5, wz, 0.05, 1.0, 0.05, "m_iron", yaw, collide=False)
    for lx, ly, lz in ((cx, 5.6, -3.2), (cx, 2.6, edge - ld / 2), (cx, 5.6, edge - ld / 2)):
        wx, wz = at(lx, lz); light(I_, wx, fl + ly, wz, (1, 0.84, 0.64), 3.2, 14.0)
        box(I_, "Tube", wx, fl + ly + (0.92 if ly > 4 else 0.25), wz, 2.4, 0.06, 0.16, "m_lamp", yaw, collide=False)
    theme = theme or ["cafe", "library", "workshop", "office"][city_n % 4]; city_n += 1
    B_ = -dep + 0.55                                         # against the back wall
    fp = lambda m: FP + m + ".gltf"; sp = lambda m: SCI + "Props/" + m + ".gltf"
    if theme == "cafe":
        for i, lx in enumerate([x0 + 4.2, cx + 1.2, x1 - 2.3]):
            put([(fp("Table_Large"), lx, 0, -3.6 - (i % 2) * 0.8, 0, "box"), (fp("Chair_1"), lx - 0.7, 0, -4.7 - (i % 2) * 0.8, 0, None),
                 (fp("Chair_1"), lx + 0.7, 0, -2.5 - (i % 2) * 0.8, math.pi, None), (fp("Mug"), lx + 0.4, 0.82, -3.5 - (i % 2) * 0.8, 0.5, None),
                 (fp("CandleStick"), lx, 0.82, -3.7 - (i % 2) * 0.8, 0, None)])
        put([(fp("Workbench"), cx - 1, 0, edge - 1.6, 0, "box"), (fp("Workbench"), cx + 1.1, 0, edge - 1.6, 0, "box"), (fp("Bottle_1"), cx - 0.6, 0.9, edge - 1.6, 0, None),
             (fp("Bookcase_2"), cx, 0, B_, 0, "box"), (fp("Cabinet"), cx + 1.7, 0, B_, 0, "box"), (fp("Barrel"), x1 - 0.9, 0, B_ + 0.3, 0, "box"), (fp("Barrel_Apples"), x1 - 0.9, 0, B_ + 1.6, 0, "box")])
    elif theme == "library":
        n_ = int((x1 - cx) // 1.6)
        put([(fp("Bookcase_2"), cx - 1.6 + i * 1.6, 0, B_, 0, "box") for i in range(n_ + 1)])
        put([(fp("Bookcase_2"), x1 - 0.5, 0, -2.4 - i * 1.6, -math.pi / 2, "box") for i in range(3)])
        put([(fp("Table_Large"), cx, 0, -4.0, 0, "box"), (fp("Book_Stack_1"), cx - 0.6, 0.82, -4.0, 0.4, None), (fp("Book_Stack_2"), cx + 0.5, 0.82, -3.9, 1.2, None),
             (fp("Chair_1"), cx - 0.6, 0, -5.0, 0, None), (fp("Chair_1"), cx + 0.6, 0, -3.0, math.pi, None), (fp("CandleStick_Stand"), x1 - 1.2, 0, -7.2, 0, None), (fp("BookStand"), cx - 2, 0, edge - 1.3, 0, "box")])
    elif theme == "workshop":
        put([(fp("Workbench"), cx, 0, B_ + 0.1, 0, "box"), (fp("Workbench_Drawers"), cx + 2.2, 0, B_ + 0.1, 0, "box"), (fp("Anvil_Log"), cx, 0, -4.2, 0.4, "box"),
             (fp("WeaponStand"), x1 - 0.8, 0, -3.4, -math.pi / 2, "box"), (fp("Peg_Rack"), cx - 2, 1.5, B_ - 0.25, 0, None), (fp("Crate_Wooden"), x1 - 1.1, 0, B_ + 0.5, 0.1, "box"),
             (fp("Crate_Wooden"), x1 - 1.2, 0, B_ + 2.0, 0.5, "box"), (fp("Crate_Metal"), x1 - 2.6, 0, B_ + 0.6, 0.2, "box"), (fp("Barrel"), x1 - 0.9, 0, -5.2, 0, "box"), (fp("Bucket_Metal"), cx + 1.2, 0, -4.8, 0, None)])
    else:
        put([(sp("Prop_Computer"), cx - 1.4 + i * 1.5, 0, B_ + 0.2, 0, "box") for i in range(3)])
        put([(fp("Table_Large"), cx + 1.5, 0, -3.8, 0, "box"), (fp("Stool"), cx + 1.0, 0, -4.8, 0, None), (fp("Stool"), cx + 2.1, 0, -2.8, 0, None), (sp("Prop_ItemHolder"), x1 - 0.9, 0, -5.4, -math.pi / 2, "box"),
             (sp("Prop_Crate3"), x1 - 1.1, 0, B_ + 0.6, 0.2, "box"), (sp("Prop_Crate4"), x1 - 1.0, 0, B_ + 2.1, 0, "box"), (fp("Scroll_1"), cx + 1.6, 0.82, -3.8, 0.7, None)])
    L_ = LOFT + 0.02                                         # the loft: somebody lives up here
    put([(fp("Bed_Twin1" if city_n % 2 else "Bed_Twin2"), x1 - 1.3, L_, B_ + 0.9, 0, "box"), (fp("Nightstand_Shelf"), x1 - 2.7, L_, B_, 0, None), (fp("Cabinet"), cx, L_, B_ - 0.1, 0, "box"),
         (fp("Bookcase_2"), cx - 1.8, L_, B_ - 0.1, 0, "box"), (fp("CandleStick_Triple"), cx, L_ + 1.0, B_ - 0.1, 0, None), (fp("Stool"), cx + 0.6, L_, edge - 1.6, 0, None), (fp("Vase_2"), x0 + 0.7, L_, B_, 0, None)])
    if loot:
        wx, wz = at(cx - 3.4 if W_ > 13 else cx - 3.2, B_ + 0.2); chest(parent, wx, wz, yaw, y=fl + LOFT + 0.03, **loot)
    return g

building = since(2, building)

# ================================================================ DOWNTOWN (hub)
D = group("Downtown", W)
plane(D, "Asphalt", 0, 0, 116, 116, "m_asphalt", 0.02)
CELL = 36
btypes = ["Building_Large_2", "Building_Medium_2_001", "Building_Small_1", "Building_Medium_2_001",
          "Building_Large_2", "Building_Small_1", "Building_Small_1", "Building_Large_2"]
k = 0
for cx in (-1, 0, 1):
    for cz in (-1, 0, 1):
        if cx == 0 and cz == 0: continue
        rel = CITY + btypes[k] + ".gltf"; k += 1
        face_x = (cz == 0) or (cx * cz < 0)
        yaw = (-math.pi/2 if cx > 0 else math.pi/2) if face_x else (math.pi if cz > 0 else 0.0)
        building(D, rel, cx*CELL, cz*CELL, yaw)
for x, z in [(11,11),(-11,11),(11,-11),(-11,-11),(25,25),(-25,-25),(25,-25),(-25,25)]:
    place(D, CITY + "Prop_Planter_Single.gltf", x, z)
for x in range(-8, 9, 4):
    for (bx, bz) in [(x, -13), (x, 13), (13, x), (-13, x)]:
        place(D, CITY + "Prop_Bollard.gltf", bx, bz)
for x, z in [(4,4),(-18,10),(18,-10),(10,-30),(-10,30),(40,0),(-40,0)]:
    place(D, CITY + "Prop_ManholeCover.gltf", x, z, y=0.02)
B = MON + "Blob/glTF/"
for (x, z), nm, mdl, hp in [((0,-9),"Gloop",B+"GreenBlob.gltf",80), ((18,4),"Spikeball",B+"GreenSpikyBlob.gltf",110),
                            ((-18,-4),"Shadow Ninja",B+"Ninja.gltf",90), ((4,18),"Street Wizard",B+"Wizard.gltf",120),
                            ((-4,-18),"Pinkle",B+"PinkBlob.gltf",60), ((18,30),"Alley Orc",B+"Orc.gltf",140),
                            ((-30,18),"Coo",B+"Pigeon.gltf",50), ((30,-18),"Space Blob",B+"Alien.gltf",100)]:
    monster(D, nm, x, z, mdl, 0.6, hp, wander=7)
# (hub has no floating sign; the HUD zone banner names it)

# roads from the city's street exits to each zone
R = group("Roads", W)
road(R, [(-56, -18), (-108, -18)], 8)
road(R, [(56, 18), (94, 18)], 8)
road(R, [(-18, -56), (-18, -102)], 8)
road(R, [(18, 56), (18, 110)], 8)

# ================================================================ OAKVALE VILLAGE (west)
VX, VZ = -122, -18
V = group("Village", W)
plane(V, "Square", VX, VZ, 30, 30, "m_cobble", 0.02)
sign(V, "KUSUMKHERA", VX + 12, VZ, 8)

def house(cx, cz, w, d, yaw, style, parent=None, loot=None):
    """Modular medieval house you can walk into: wall ring (door front-centre, windows), corner posts, tiled roof,
       plank floor, furniture, hearth light."""
    global house_n
    g = group(uname("House"), parent or V)
    wall = {"plaster": ("Wall_Plaster_Straight", "Wall_Plaster_Door_Round", "Wall_Plaster_Window_Wide_Round"),
            "brick":   ("Wall_UnevenBrick_Straight", "Wall_UnevenBrick_Door_Round", "Wall_UnevenBrick_Window_Wide_Round")}[style]
    segs = []  # (lx, lz, lyaw, kind)
    nx, nz = w // 2, d // 2
    for i in range(nx):
        lx = -w/2 + 1 + 2*i
        segs.append((lx,  d/2, 0.0, 1 if i == nx//2 else 2 if i % 2 == 0 else 0))
        segs.append((lx, -d/2, math.pi, 2 if i % 2 else 0))
    for j in range(nz):
        lz = -d/2 + 1 + 2*j
        segs.append((-w/2, lz, -math.pi/2, 2 if j % 2 else 0))
        segs.append(( w/2, lz,  math.pi/2, 2 if j % 2 == 0 else 0))
    for lx, lz, ly, kind in segs:
        ox, oz = rot2(lx, lz, yaw)
        place(g, MED + wall[kind] + ".gltf", cx + ox, cz + oz, yaw + ly)
        if kind == 2: place(g, MED + "Window_Wide_Round1.gltf", cx + ox, cz + oz, yaw + ly)
    for sx in (-1, 1):
        for sz in (-1, 1):
            ox, oz = rot2(sx*w/2, sz*d/2, yaw)
            place(g, MED + "Corner_Exterior_Wood.gltf", cx + ox, cz + oz, yaw)
    place(g, MED + f"Roof_RoundTiles_{w}x{d}.gltf", cx, cz, yaw, y=3.0)
    for end, ey in ((d/2, 0.0), (-d/2, math.pi)):             # gables close the roof at both ends
        ox, oz = rot2(0, end, yaw); place(g, MED + f"Roof_Front_Brick{w}.gltf", cx + ox, cz + oz, yaw + ey, y=3.0)
    ox, oz = rot2(w/2 - 1.2, -d/2 + 1.5, yaw)
    place(g, MED + "Prop_Chimney.gltf", cx + ox, cz + oz, yaw, y=4.6)
    # collision: four walls with a gap for the door
    at = lambda lx, lz: tuple(a + b for a, b in zip((cx, cz), rot2(lx, lz, yaw)))
    def wall_col(n, lx, lz, sx, sz, y=1.6, h=3.2):
        wx, wz = at(lx, lz); solid(g, n, wx, y, wz, sx, h, sz, yaw)
    dx = -w/2 + 1 + 2 * (nx // 2); gap = 0.75                 # doorway centre
    wall_col("WL", -w/2, 0, 0.4, d); wall_col("WR", w/2, 0, 0.4, d); wall_col("WB", 0, -d/2, w, 0.4)
    wall_col("WF1", (-w/2 + dx - gap) / 2, d/2, dx - gap + w/2, 0.4); wall_col("WF2", (w/2 + dx + gap) / 2, d/2, w/2 - dx - gap, 0.4)
    paint_rect("R", cx, cz, w + 1.0, d + 1.0, yaw)
    ox, oz = rot2(dx, d/2 + 1.6, yaw); paint_disc("R", cx + ox, cz + oz, 1.5)
    I_ = interior(g, cx, 0, cz, w/2, 4.0, d/2, yaw)
    put = lambda items: furnish(I_, cx, 0, cz, yaw, items)
    fp = lambda m: FP + m + ".gltf"
    put([(MED + "Floor_WoodDark.gltf", -w/2 + 1 + 2*i, 0.03, -d/2 + 1 + 2*j, 0, None) for i in range(nx) for j in range(nz)])
    wx, wz = at(dx - 0.53, d/2 - 0.05); door(I_, MED + f"Door_{[1, 2, 4, 8][house_n % 4]}_Round.gltf", wx, 0, wz, yaw, 1.75, 0.53)
    wx, wz = at(0, 0); box(I_, "Beam", wx, 3.1, wz, w - 0.2, 0.22, 0.22, "m_wood", yaw, collide=False)
    light(I_, wx, 2.3, wz, (1, 0.8, 0.58), 3.2, 9.0)
    k = house_n; house_n += 1
    L, B_ = w/2 - 0.35, -d/2 + 0.35                           # inner faces
    put([(fp("Chandelier"), 0, 3.05, 0, 0, None), (fp("Bed_Twin1" if k % 2 else "Bed_Twin2"), -L + 1.0, 0.04, B_ + 1.3, 0, "box"),
         (fp("Nightstand_Shelf"), -L + 2.3, 0.04, B_ + 0.25, 0, None), (fp("Bookcase_2"), L - 0.85, 0.04, B_ + 0.25, 0, "box"),
         (fp("Cabinet"), L - 0.22, 0.04, B_ + 1.9, -math.pi/2, "box"), (fp("CandleStick_Triple"), L - 0.22, 1.04, B_ + 1.9, 0, None)])
    if k % 3 == 0:
        put([(fp("Cauldron"), -L + 0.7, 0.04, d/2 - 1.1, 0, "box"), (fp("Stool"), -L + 1.6, 0.04, d/2 - 1.2, 0, None), (fp("Shelf_Small_Bottles"), -L - 0.02, 1.5, 0.6, math.pi/2, None)])
    elif k % 3 == 1:
        put([(fp("Workbench"), -L + 0.6, 0.04, d/2 - 1.6, math.pi/2, "box"), (fp("Potion_1"), -L + 0.6, 0.94, d/2 - 1.3, 0, None), (fp("Potion_4"), -L + 0.7, 0.94, d/2 - 1.9, 0, None), (fp("Barrel"), L - 0.5, 0.04, d/2 - 0.9, 0, "box")])
    else:
        put([(fp("Barrel_Apples"), -L + 0.5, 0.04, d/2 - 0.9, 0, "box"), (fp("Crate_Wooden"), -L + 0.7, 0.04, d/2 - 2.0, 0.3, "box"), (fp("Bag"), L - 0.5, 0.04, d/2 - 0.8, 0.4, None)])
    if w >= 8 or d >= 8:
        put([(fp("Table_Large"), 0.2, 0.04, -0.2, 0, "box"), (fp("Chair_1"), -0.5, 0.04, -1.2, 0, None), (fp("Chair_1"), 0.8, 0.04, 0.8, math.pi, None),
             (fp("Table_Plate"), -0.4, 0.86, -0.3, 0, None), (fp("Mug"), 0.7, 0.86, -0.1, 0.4, None), (fp("Candle_2"), 0.2, 0.86, -0.2, 0, None)])
    if loot:
        wx, wz = at(L - 0.8, d/2 - 1.6 if k % 3 != 1 else 0.6); chest(g, wx, wz, yaw - math.pi/2, y=0.05, **loot)

house_n = 0
house(VX - 8, VZ - 19, 6, 6, 0.0, "plaster")
house(VX + 8, VZ - 20, 6, 8, 0.0, "brick")
house(VX - 8, VZ + 20, 8, 8, math.pi, "brick")
house(VX + 9, VZ + 19, 6, 6, math.pi, "plaster")
house(VX - 21, VZ - 4, 6, 8, math.pi/2, "plaster")
house(VX - 21, VZ + 8, 6, 6, math.pi/2, "brick")
# market + clutter
for i, (dx, dz) in enumerate([(-6, -6), (-6, 0), (-6, 6)]):
    place(V, FP + "Stall_Empty.gltf", VX + dx, VZ + dz, math.pi/2, collide="box")
    place(V, FP + ["FarmCrate_Apple", "FarmCrate_Carrot", "Barrel_Apples"][i] + ".gltf", VX + dx + 1.6, VZ + dz + 0.8)
for dx, dz, m in [(4,-9,"Barrel"),(5,-9.6,"Barrel"),(4.5,9,"Crate_Wooden"),(6,9.5,"Crate_Wooden"),(2,-11,"Bench"),(2,11,"Bench")]:
    place(V, FP + m + ".gltf", VX + dx, VZ + dz, random.random()*0.4)
place(V, MED + "Prop_Wagon.gltf", VX + 7, VZ + 3, 0.3, collide="box")
# shopkeeper behind the middle stall: basic gear only
npc(V, "Merchant Tobin", VX - 7.6, VZ, math.pi / 2,
    [CHR + "Superhero_Male_Head.gltf", CHR + "Hair_Buzzed.gltf", CHR + "Hair_Beard.gltf", OUT + "Male_Peasant.gltf"],
    OUT + "T_Peasant_2_BaseColor.png", (0.45, 0.3, 0.18), max_price=30, stock=("weapon", "armor", "charm", "treat", "tool"),
    greeting="Welcome to Kusumkhera! Starter gear here. Fancier stuff in the Bhotia Bazaar and the Purani Mandi.")
# Creature Ledger (party storage + rest). Interim spot; M5 moves it into the Sanctuary.
nodes.append('[node name="Ledger" type="Node3D" parent="%s"]\nposition = Vector3(%.2f, 0.03, %.2f)\nrotation = Vector3(0, %.5f, 0)\n'
             'script = ExtResource("%s")\nmodel_scene = ExtResource("%s")\n'
             % (V, VX + 4, VZ - 12.5, 0.0, ext_id("scripts/ledger.gd", "Script"), ext_id(FP + "BookStand.gltf")))
nodes.append('[node name="Col" type="StaticBody3D" parent="%s/Ledger"]\n\n[node name="S" type="CollisionShape3D" parent="%s/Ledger/Col"]\n'
             'position = Vector3(0, 0.6, 0)\nshape = SubResource("%s")\n' % (V, V, sub("box_chest", '[sub_resource type="BoxShape3D" id="ID"]\nsize = Vector3(1.3, 0.8, 0.8)\n')))
for i in range(6):
    place(V, MED + "Prop_WoodenFence_Single.gltf", VX - 14 + 2.06*i, VZ + 12.5)
BG = MON + "Big/glTF/"
for (dx, dz), nm, mdl, sc, hp in [((0,-4),"Clucky",B+"Chicken.gltf",0.45,40), ((2,5),"Bok",B+"Chicken.gltf",0.45,40),
                                  ((-3,8),"Whiskers",B+"Cat.gltf",0.5,60), ((9,-4),"Barkley",B+"Dog.gltf",0.55,70),
                                  ((-10,-8),"Mushnub",B+"Mushnub.gltf",0.5,90), ((10,10),"Bunbun",BG+"Bunny.gltf",0.5,80),
                                  ((-12,4),"Elder Mushnub",B+"Mushnub_Evolved.gltf",0.55,150)]:
    monster(V, nm, VX + dx, VZ + dz, mdl, sc, hp, wander=8)

# ================================================================ TRAINING GROUNDS (north)
TX, TZ = -18, -116
T = group("Training", W)
plane(T, "Yard", TX, TZ, 28, 28, "m_dirt", 0.02)
sign(T, "PANCHAKKI AKHARA", TX, TZ + 15, 8)
n = 13
for i in range(n):        # fence ring, gap on the south side for the road
    a = -13 + 2.06*i + 1.03
    place(T, MED + "Prop_WoodenFence_Single.gltf", TX + a, TZ - 13.5, collide=(2.06, 1.0, 0.3, 0, 0.5, 0))
    if abs(a) > 4:   # gaps west + east (ring road) and south (spoke)
        place(T, MED + "Prop_WoodenFence_Single.gltf", TX - 13.5, TZ + a, math.pi/2, collide=(2.06, 1.0, 0.3, 0, 0.5, 0))
        place(T, MED + "Prop_WoodenFence_Single.gltf", TX + 13.5, TZ + a, math.pi/2, collide=(2.06, 1.0, 0.3, 0, 0.5, 0))
        place(T, MED + "Prop_WoodenFence_Single.gltf", TX + a, TZ + 13.5, collide=(2.06, 1.0, 0.3, 0, 0.5, 0))
chest(T, TX + 11, TZ - 8, -1.57, coins=35, xp=10)
for row, dz in enumerate((-7, -2)):
    for col, dx in enumerate((-8, -4, 0, 4, 8)):
        monster(T, "Training Dummy", TX + dx, TZ + dz, FP + "Dummy.gltf", 1.0, 120, height=1.9, radius=0.4, wander=0)
for dx, dz, m, yaw in [(-11,-11,"WeaponStand",0.6),(11,-11,"WeaponStand",-0.6),(-11,4,"Barrel",0),(-10.2,4.6,"Barrel",0),
                       (11,4,"Anvil",0.3),(10,6,"Workbench",-1.57),(-11,8,"Bench",1.57),(6,-11,"Crate_Wooden",0.2)]:
    place(T, FP + m + ".gltf", TX + dx, TZ + dz, yaw, collide="box")
monster(T, "Sparring Orc", TX + 5, TZ + 6, BG + "Orc.gltf", 0.6, 250, wander=4)
monster(T, "Ninja Sensei", TX - 5, TZ + 6, BG + "Ninja.gltf", 0.6, 220, wander=4)

# ================================================================ WILD GROVE (east)
GX, GZ = 124, 18
G = group("Grove", W)
plane(G, "Meadow", GX, GZ, 64, 64, "m_grove", 0.01)
sign(G, "GAULAPAR GROVE", GX - 20, GZ, 9)
def scatter(models, count, rmin, rmax, scale=(0.8, 1.3), collide=None, avoid_road=True):
    placed = 0; tries = 0
    while placed < count and tries < count * 20:
        tries += 1
        a = random.random()*math.tau; r = random.uniform(rmin, rmax)
        x, z = GX + math.cos(a)*r, GZ + math.sin(a)*r
        if avoid_road and ((x < GX - 6 and abs(z - GZ) < 6) or (abs(x - GX) < 6 and abs(z - GZ) > 6)):
            continue   # keep the west / north / south entrance paths clear
        place(G, NAT + random.choice(models) + ".gltf", x, z, random.random()*math.tau,
              scale=round(random.uniform(*scale), 2), collide=collide)
        placed += 1
scatter(["CommonTree_1","CommonTree_2","CommonTree_3","CommonTree_4","Pine_1","Pine_2","Pine_3","TwistedTree_1","TwistedTree_2"],
        30, 14, 31, collide=(0.8, 4, 0.8, 0, 2, 0))
scatter(["Rock_Medium_1","Rock_Medium_2","Rock_Medium_3"], 10, 9, 28, collide=(2.0, 1.6, 2.0, 0, 0.8, 0))
scatter(["Bush_Common","Bush_Common_Flowers","Fern_1","Plant_1_Big","Plant_7_Big"], 22, 6, 29)
scatter(["Grass_Common_Tall","Grass_Wispy_Tall","Grass_Common_Short","Clover_1"], 40, 3, 29)
scatter(["Flower_3_Group","Flower_4_Group","Mushroom_Common","Mushroom_Laetiporus"], 22, 4, 26)
FL = MON + "Flying/glTF/"
for (dx, dz), nm, mdl, sc, hp in [((-6,-8),"Emberwing",FL+"Dragon.gltf",0.6,140), ((7,-10),"Buzzbee",FL+"Armabee.gltf",0.55,90),
                                  ((10,6),"Pebbling",FL+"Goleling.gltf",0.6,120), ((-8,10),"Wisp",FL+"Ghost.gltf",0.55,80),
                                  ((0,14),"Squidle",FL+"Squidle.gltf",0.55,90), ((14,-2),"Hywirl",FL+"Hywirl.gltf",0.55,100),
                                  ((-12,-2),"Yeti",BG+"Yeti.gltf",0.65,180), ((4,-16),"Dino",BG+"Dino.gltf",0.65,170),
                                  ((-4,16),"Hopper",BG+"Frog.gltf",0.6,110), ((15,12),"Cactoro",BG+"Cactoro.gltf",0.6,130)]:
    monster(G, nm, GX + dx, GZ + dz, mdl, sc, hp, wander=7, speed=2.2)
chest(G, GX + 26, GZ - 4, 1.57, coins=60, xp=20, item="ember_charm")
monster(G, "MUSHROOM KING", GX + 2, GZ, BG + "MushroomKing.gltf", 1.0, 600, radius=1.0, wander=3, speed=1.2, boss=True)

# ================================================================ RESEARCH LAB (south)
LX, LZ = 18, 122
L = group("Lab", W)
sign(L, "UNIVERSITY LAB", LX, LZ - 12, 9)
NXT, NZT = 5, 4
WALLS = ["WallAstra_Straight", "WallAstra_Straight_Window", "WallBand_Straight", "WallAstra_Straight_Divided"]
for i in range(NXT):
    for j in range(NZT):
        x = LX + (i - (NXT-1)/2) * 4; z = LZ + (j - (NZT-1)/2) * 4
        place(L, SCI + "Platforms/" + ("Platform_Metal" if (i + j) % 2 else "Platform_DarkPlates") + ".gltf", x, z, y=0.03)
        edges = []
        if i == 0 and j != 1: edges.append(0.0)            # side doors at j == 1 (ring road)
        if i == NXT-1 and j != 1: edges.append(math.pi)
        if j == 0 and i != NXT//2: edges.append(-math.pi/2)    # entrance gap, north side
        if j == NZT-1: edges.append(math.pi/2)
        for e in edges:
            place(L, SCI + "Walls/" + WALLS[(i*3 + j + int(e*2)) % len(WALLS)] + ".gltf", x, z, e,
                  collide=(1.2, 3.0, 4.0, -2.17, 1.5, 0))
for dx, dz, m, yaw in [(-6,5.6,"Prop_Computer",math.pi),(-3,5.6,"Prop_Computer",math.pi),(6,5.6,"Prop_Computer",math.pi),
                       (-7.5,-3,"Prop_Crate3",0.3),(-7.4,-1.4,"Prop_Crate4",0),(7.3,-4,"Prop_Barrel_Large",0),
                       (7.3,1,"Prop_Chest",-1.57),(0,0,"Prop_Light_Floor",0),(-4,-5,"Prop_Light_Floor",0),(4,-5,"Prop_Light_Floor",0)]:
    place(L, SCI + "Props/" + m + ".gltf", LX + dx, LZ + dz, yaw, y=0.03, collide="box")
chest(L, LX + 7, LZ + 5, math.pi, coins=50, xp=15, item="swift_charm")
for dx, m in [(-4.5,"Alien_Cyclop"),(0,"Alien_Oculichrysalis"),(4.5,"Alien_Scolitex")]:   # specimens on display
    place(L, SCI + "Aliens/" + m + ".gltf", LX + dx, LZ + 3, math.pi, y=1.15)
LAB_TOP = bounds(SCI + "Walls/WallAstra_Straight.gltf")[1][1]
LI = interior(L, LX, 0, LZ, NXT * 2, LAB_TOP, NZT * 2, 0.0)
box(L, "Roof", LX, LAB_TOP + 0.15, LZ, NXT * 4 + 0.8, 0.3, NZT * 4 + 0.8, "m_plate")
for dx in (-6, 0, 6):
    box(LI, "Strip", LX + dx, LAB_TOP - 0.03, LZ, 0.18, 0.05, NZT * 4 - 1.5, "m_neon", collide=False)
    light(LI, LX + dx, LAB_TOP - 1.2, LZ, (0.75, 0.93, 1), 3.6, 13.0)
paint_rect("B", LX, LZ, NXT * 4 + 1.5, NZT * 4 + 1.5)
for (dx, dz), nm, mdl, sc, hp in [((-4,-2),"Specimen X-1",BG+"Alien.gltf",0.6,150), ((4,-1),"Specimen X-2",B+"Alien.gltf",0.6,100),
                                  ((0,-12),"Lab Escapee",BG+"BlueDemon.gltf",0.6,160), ((6,-14),"Glub",FL+"Glub.gltf",0.55,90)]:
    monster(L, nm, LX + dx, LZ + dz, mdl, sc, hp, wander=3 if abs(dz) < 6 else 6)

def sci_hall(parent, cx, cz, nx, nz, doors, items=(), loot=None):
    """Roofed sci-fi hall on a 4 m grid. doors = [(side, index)] with side N / S / E / W."""
    g = group(uname("Hall"), parent)
    paint_rect("B", cx, cz, nx * 4 + 1.5, nz * 4 + 1.5)
    for i in range(nx):
        for j in range(nz):
            x = cx + (i - (nx-1)/2) * 4; z = cz + (j - (nz-1)/2) * 4
            place(g, SCI + "Platforms/" + ("Platform_Metal" if (i + j) % 2 else "Platform_DarkPlates") + ".gltf", x, z, y=0.03)
            for side, on, idx, e in (("W", i == 0, j, 0.0), ("E", i == nx-1, j, math.pi), ("N", j == 0, i, -math.pi/2), ("S", j == nz-1, i, math.pi/2)):
                if on and (side, idx) not in doors:
                    place(g, SCI + "Walls/" + WALLS[(i*3 + j + int(e*2)) % len(WALLS)] + ".gltf", x, z, e, collide=(1.2, 3.0, 4.0, -2.17, 1.5, 0))
    top = bounds(SCI + "Walls/WallAstra_Straight.gltf")[1][1]
    box(g, "Roof", cx, top + 0.15, cz, nx * 4 + 0.8, 0.3, nz * 4 + 0.8, "m_plate")
    I_ = interior(g, cx, 0, cz, nx * 2, top, nz * 2, 0.0)
    for i in range(nx):
        x = cx + (i - (nx-1)/2) * 4
        box(I_, "Strip", x, top - 0.03, cz, 0.18, 0.05, nz * 4 - 1.5, "m_neon", collide=False)
        if i % 2 == 0: light(I_, x, top - 1.2, cz, (0.75, 0.93, 1), 3.6, 13.0)
    furnish(I_, cx, 0.05, cz, 0.0, [(SCI + "Props/" + m + ".gltf", lx, 0, lz, ly, "box") for m, lx, lz, ly in items])
    if loot:
        chest(g, cx + loot.pop("dx"), cz + loot.pop("dz"), loot.pop("yaw"), y=0.05, **loot)

sci_hall = since(3, sci_hall)

# ================================================================ hybrid districts (diagonals)
def ring(parent, cx, cz, models, count, rmin, rmax, scale=(0.8, 1.3), collide=None, keep=()):
    """Random scatter in an annulus around (cx, cz); keep = [(x, z, r)] circles to leave empty (paths, plazas)."""
    placed = tries = 0
    while placed < count and tries < count * 30:
        tries += 1
        a = random.random() * math.tau; r = random.uniform(rmin, rmax)
        x, z = cx + math.cos(a) * r, cz + math.sin(a) * r
        if any(math.hypot(x - kx, z - kz) < kr for kx, kz, kr in keep): continue
        rel, yaw, sc = random.choice(models), random.random() * math.tau, round(random.uniform(*scale), 2)
        if collide and any(math.hypot(x - dx, z - dz) < 2.2 for dx, dz in doorsteps):
            uname(os.path.basename(rel).split(".")[0])       # leave the door free, keep the other names as they were
        else:
            place(parent, rel, x, z, yaw, scale=sc, collide=collide)
        placed += 1

# ---------------------------------------------------------------- IVY RUINS (NW): downtown swallowed by the forest
IX, IZ = -92, -92
I = group("Ruins", W)
plane(I, "Moss", IX, IZ, 54, 54, "m_moss", 0.012)
sign(I, "BITHORIA RUINS", IX, IZ + 14, 9)
IVY_ROADS = (0.785, 2.32, 5.69)     # directions (rad) of the three roads into the ruins: Downtown, Oakvale, Training
for rel, ang, dist in [("Building_Small_1", 1.55, 20), ("Building_Medium_2_001", 3.3, 21), ("Building_Large_2", 4.5, 23)]:
    x, z = IX + math.cos(ang) * dist, IZ + math.sin(ang) * dist
    building(I, CITY + rel + ".gltf", x, z, facing(IX, IZ, x, z))
for k in range(5):          # broken brick walls with ivy, around the plaza
    a = 0.3 + k * 1.25; x, z = IX + math.cos(a) * 11, IZ + math.sin(a) * 11; yaw = facing(IX, IZ, x, z)
    for j in range(-1, 2 - (k % 2)):
        ox, oz = rot2(j * 2.0, 0, yaw)
        place(I, MED + ("Wall_UnevenBrick_Straight" if j else "Wall_UnevenBrick_Window_Wide_Round") + ".gltf", x + ox, z + oz, yaw,
              collide=(2.0, 3.1, 0.4, 0, 1.55, 0))
        vx, vz = rot2(j * 2.0, 0.35, yaw)
        place(I, MED + random.choice(["Prop_Vine1", "Prop_Vine2", "Prop_Vine4", "Prop_Vine5"]) + ".gltf", x + vx, z + vz, yaw, y=3.0)
keep_i = [(IX, IZ, 6)] + [(IX + math.cos(a) * r, IZ + math.sin(a) * r, 4.5) for a in IVY_ROADS for r in range(8, 30, 4)]
ring(I, IX, IZ, [NAT + m + ".gltf" for m in ["TwistedTree_3", "TwistedTree_4", "DeadTree_1", "DeadTree_2", "DeadTree_3", "CommonTree_5"]],
     14, 6, 26, collide=(0.8, 4, 0.8, 0, 2, 0), keep=keep_i)
ring(I, IX, IZ, [NAT + m + ".gltf" for m in ["Rock_Medium_1", "Rock_Medium_2", "Bush_Common", "Fern_1", "Plant_7_Big"]], 18, 3, 24, keep=keep_i)
ring(I, IX, IZ, [MED + m + ".gltf" for m in ["Prop_Brick1", "Prop_Brick2", "Prop_Brick3", "Prop_Brick4"]] + [FP + "Vase_Rubble_Medium.gltf"], 26, 2, 16)
ring(I, IX, IZ, [NAT + m + ".gltf" for m in ["Grass_Wispy_Tall", "Grass_Common_Tall", "Clover_2", "Mushroom_Common"]], 34, 2, 25, keep=keep_i)
for k in range(3):
    place(I, CITY + "Prop_ManholeCover.gltf", IX - 4 + k * 5, IZ + 3 - k * 2, y=0.02)
chest(I, IX + math.cos(4.05) * 13.5, IZ + math.sin(4.05) * 13.5, facing(IX, IZ, IX + math.cos(4.05), IZ + math.sin(4.05)),
      coins=70, xp=25, item="shadow_cloak")   # hidden behind a ruined wall
for (dx, dz), nm, mdl, sc, hp in [((-6, 4), "Ruin Monkey", BG + "Monkroose.gltf", 0.6, 130), ((7, -5), "Tribal Chief", BG + "Tribal.gltf", 0.65, 170),
                                  ((3, 9), "Skull Orc", BG + "Orc_Skull.gltf", 0.62, 190), ((-9, -7), "Bone Wisp", FL + "Ghost_Skull.gltf", 0.55, 110),
                                  ((10, 4), "Mask Imp", FL + "Tribal.gltf", 0.55, 100)]:
    monster(I, nm, IX + dx, IZ + dz, mdl, sc, hp, wander=6, speed=2.3)

# ---------------------------------------------------------------- NEON BAZAAR (NE): sci-fi market in a city block
NX, NZ = 92, -90
N = group("Bazaar", W)
sign(N, "BHOTIA BAZAAR", NX, NZ + 15, 10)
tiles = ["Platform_Metal", "Platform_DarkPlates", "Platform_Squares", "Platform_3Plates"]
for i in range(6):
    for j in range(6):
        place(N, SCI + "Platforms/" + tiles[(i * 7 + j * 3) % 4] + ".gltf", NX - 10 + i * 4, NZ - 10 + j * 4, y=0.03)
for rel, x, z in [("Building_Large_2", NX - 2, NZ - 25), ("Building_Medium_2_001", NX + 24, NZ - 8), ("Building_Small_1", NX - 22, NZ - 24)]:
    building(N, CITY + rel + ".gltf", x, z, facing(NX, NZ, x, z))   # north / east only: roads come in from W, SW, SE
for k in range(8):          # neon colonnade around the plaza
    a = k / 8 * math.tau + 0.39; x, z = NX + math.cos(a) * 13.5, NZ + math.sin(a) * 13.5
    place(N, SCI + "Columns/" + ("Column_Astra" if k % 2 else "Column_Pipes") + ".gltf", x, z, facing(NX, NZ, x, z), collide=(0.8, 4, 0.8, 0, 2, 0))
    place(N, SCI + "Props/Prop_Light_Floor.gltf", NX + math.cos(a) * 11.5, NZ + math.sin(a) * 11.5, facing(NX, NZ, x, z), y=0.05)
for k, (dx, dz) in enumerate([(-7, -6), (-7, 0), (-7, 6), (7, -6), (7, 6)]):
    yaw = math.pi / 2 if dx < 0 else -math.pi / 2
    place(N, FP + ("Stall_Empty" if k % 2 == 0 else "Stall_Cart_Empty") + ".gltf", NX + dx, NZ + dz, yaw, collide="box")
    place(N, SCI + "Props/" + ["Prop_Computer", "Prop_Crate3", "Prop_ItemHolder", "Prop_Crate4", "Prop_Computer"][k] + ".gltf",
          NX + dx + (1.4 if dx < 0 else -1.4), NZ + dz + 0.9, yaw, y=0.05)
for dx, dz, m in [(-3, -9, "Prop_Barrel_Large"), (3, -9.5, "Prop_Crate3"), (4, -8.6, "Prop_Crate4"), (-9, 10, "Prop_Chest"), (9, -10, "Prop_Fan_Small")]:
    place(N, SCI + "Props/" + m + ".gltf", NX + dx, NZ + dz, random.random(), y=0.05, collide="box")
for dx in (-3, 3):
    place(N, CITY + "Decal_Crosswalk.gltf", NX + dx, NZ + 12.5, y=0.06)
npc(N, "Gadgeteer Vex", NX + 6.6, NZ, -math.pi / 2,
    [CHR + "Superhero_Female_Head.gltf", CHR + "Hair_Long.gltf", OUT + "Female_Ranger.gltf"], OUT + "T_Ranger_3_BaseColor.png",
    (0.15, 0.55, 0.65), stock=("weapon", "charm", "treat", "tool"), greeting="Fresh tech, old magic. Weapons and charms, no refunds.")
for (dx, dz), nm, mdl, sc, hp in [((-3, 3), "Alpaking", FL + "Alpaking.gltf", 0.55, 90), ((4, 5), "Alpaca Tycoon", FL + "Alpaking_Evolved.gltf", 0.6, 160),
                                  ((0, -5), "Queen Armabee", FL + "Armabee_Evolved.gltf", 0.6, 150), ((-4, -3), "Scrap Golem", FL + "Goleling_Evolved.gltf", 0.65, 200),
                                  ((2, 9), "Neon Birb", BG + "Birb.gltf", 0.55, 80)]:
    monster(N, nm, NX + dx, NZ + dz, mdl, sc, hp, wander=5)

# ---------------------------------------------------------------- OLD QUARTER (SW): medieval houses on modern streets
QX, QZ = -90, 92
Q = group("Quarter", W)
plane(Q, "Cobbles", QX, QZ, 40, 40, "m_cobble", 0.012)
plane(Q, "Street", QX, QZ, 8, 40, "m_street", 0.016)
plane(Q, "CrossStreet", QX, QZ, 40, 8, "m_street", 0.017)
sign(Q, "PURANI MANDI", QX, QZ - 14, 9)
house(QX - 11, QZ - 12, 8, 8, math.pi / 2, "brick", Q)
house(QX + 13, QZ - 14, 6, 8, -math.pi / 2, "plaster", Q)
house(QX - 11, QZ + 12, 6, 6, math.pi / 2, "plaster", Q)
building(Q, CITY + "Building_Small_1.gltf", QX + 15, QZ + 14, -math.pi / 2)
for d in range(-16, 17, 4):     # bollards along the street, planters + manholes in the crossing
    if abs(d) > 5:
        for bx, bz in [(QX - 4.6, QZ + d), (QX + 4.6, QZ + d), (QX + d, QZ - 4.6), (QX + d, QZ + 4.6)]:
            place(Q, CITY + "Prop_Bollard.gltf", bx, bz)
for x, z in [(QX - 7, QZ - 7), (QX + 7, QZ - 7), (QX - 7, QZ + 7), (QX + 7, QZ + 7)]:
    place(Q, CITY + "Sidewalk_Planter.gltf", x, z, facing(QX, QZ, x, z), collide="box")
for x, z in [(QX, QZ), (QX, QZ - 10), (QX + 10, QZ)]:
    place(Q, CITY + "Prop_ManholeCover.gltf", x, z, y=0.02)
for dx, dz, yaw in [(0, -3.5, 0.0), (0, 3.5, 0.0), (-3.5, 0, math.pi / 2), (3.5, 0, math.pi / 2)]:
    place(Q, CITY + "Decal_Crosswalk.gltf", QX + dx, QZ + dz, yaw, y=0.03)
for k in range(5):
    place(Q, MED + "Prop_MetalFence_Ornament.gltf", QX + 6 + k * 2, QZ + 8, collide=(2.0, 1.5, 0.3, 0, 0.75, 0))
for dx, dz, m in [(6, -15, "Barrel"), (7, -15.5, "Barrel"), (-6, 16, "Crate_Wooden"), (-15, -5, "Bench"), (-15, 5, "Bench"), (10, 4, "Barrel_Apples")]:
    place(Q, FP + m + ".gltf", QX + dx, QZ + dz, random.random() * 0.5)
place(Q, FP + "WeaponStand.gltf", QX + 8.5, QZ - 11, -math.pi / 2, collide="box")
place(Q, FP + "Anvil.gltf", QX + 9.5, QZ - 7, 0.4, collide="box")
place(Q, FP + "Workbench.gltf", QX + 9.5, QZ - 5.3, -math.pi / 2, collide="box")
npc(Q, "Armorer Brenna", QX + 7.4, QZ - 8.5, -math.pi / 2,
    [CHR + "Superhero_Female_Head.gltf", CHR + "Hair_Buns.gltf", OUT + "Female_Peasant.gltf"], OUT + "T_Peasant_2_BaseColor.png",
    (0.55, 0.22, 0.12), stock=("armor", "tool"), greeting="Leather, mail, plate. Pick what you can carry, and what you can pay for.")
chest(Q, QX - 18, QZ + 17, 0.6, coins=55, xp=15)
for (dx, dz), nm, mdl, sc, hp in [((-6, -2), "Sparrowbit", B + "Birb.gltf", 0.5, 50), ((5, 9), "Puddlefin", B + "Fish.gltf", 0.5, 60),
                                  ((-3, 10), "Hedge Wizard", B + "Wizard.gltf", 0.55, 110), ((-10, -8), "Snowball", B + "Yeti.gltf", 0.55, 90)]:
    monster(Q, nm, QX + dx, QZ + dz, mdl, sc, hp, wander=7)

# ---------------------------------------------------------------- SKYPORT (SE): landing pads in the wilds, a dragon on top
SX, SZ = 94, 94
SP = group("Skyport", W)
plane(SP, "Field", SX, SZ, 50, 50, "m_dirt", 0.012)
sign(SP, "GAULAPAR SKYPORT", SX, SZ - 16, 10)
for dx, dz in [(0, 0), (-12, 8), (11, -9)]:
    place(SP, SCI + "Platforms/Platform_Round1.gltf", SX + dx, SZ + dz, y=0.03)
    for k in range(4):
        a = k * math.pi / 2 + math.pi / 4; x, z = SX + dx + math.cos(a) * 3.6, SZ + dz + math.sin(a) * 3.6
        place(SP, SCI + "Props/Prop_Light_Small.gltf", x, z, facing(SX + dx, SZ + dz, x, z), y=0.05)
for k in range(6):
    a = k / 6 * math.tau; x, z = SX + math.cos(a) * 17, SZ + math.sin(a) * 17
    place(SP, SCI + "Columns/Column_Pipes.gltf", x, z, 0, collide=(0.9, 5, 0.9, 0, 2.5, 0))
    place(SP, FP + "Banner_2.gltf", x + 0.5, z, facing(SX, SZ, x, z), y=4.2)
for dx, dz, m in [(-6, -12, "Prop_Barrel_Large"), (-4.6, -12.4, "Prop_Crate3"), (-5.4, -11, "Prop_Crate4"), (13, 5, "Prop_Crate3"),
                  (14, 6.2, "Prop_Crate4"), (6, 13, "Prop_Chest"), (-14, -2, "Prop_Vent_Big"), (2, -14, "Prop_AccessPoint")]:
    place(SP, SCI + "Props/" + m + ".gltf", SX + dx, SZ + dz, random.random(), y=0.05, collide="box" if m != "Prop_Vent_Big" else None)
place(SP, MED + "Prop_Wagon.gltf", SX - 6, SZ + 18, 0.8, collide="box")
for i in range(5):
    place(SP, MED + "Prop_WoodenFence_Single.gltf", SX + 4 + i * 2.06, SZ + 19, collide=(2.06, 1.0, 0.3, 0, 0.5, 0))
SKY_ROADS = (5.64, 2.49, 3.93)      # Grove, Lab, Downtown
keep_s = [(SX + math.cos(a) * r, SZ + math.sin(a) * r, 5) for a in SKY_ROADS for r in range(8, 34, 4)]
ring(SP, SX, SZ, [NAT + m + ".gltf" for m in ["Pine_1", "Pine_2", "Pine_3", "CommonTree_2"]], 12, 22, 30, collide=(0.8, 4, 0.8, 0, 2, 0), keep=keep_s)
ring(SP, SX, SZ, [NAT + m + ".gltf" for m in ["Rock_Medium_1", "Rock_Medium_3", "Bush_Common", "Grass_Common_Tall"]], 20, 6, 24,
     keep=[(SX, SZ, 5)] + keep_s)
chest(SP, SX + 16, SZ + 12, -2.3, coins=90, xp=30, item="obsidian_plate")
for (dx, dz), nm, mdl, sc, hp in [((-8, 6), "Glubzilla", FL + "Glub_Evolved.gltf", 0.65, 170), ((8, 8), "Hangar Demon", BG + "Demon.gltf", 0.65, 200),
                                  ((-10, -6), "Imp", FL + "Demon.gltf", 0.55, 110), ((6, -4), "Rotor Fish", BG + "Fish.gltf", 0.6, 120)]:
    monster(SP, nm, SX + dx, SZ + dz, mdl, sc, hp, wander=6, speed=2.3)
monster(SP, "SKY WYRM", SX, SZ, FL + "Dragon_Evolved.gltf", 1.1, 520, radius=1.1, wander=3, speed=1.6, boss=True)

# ---------------------------------------------------------------- ring road + diagonal alleys (the non-linear part)
road(R, [(-122, -34), (-120, -64), (IX, IZ), (-62, -112), (-33, -116)], 6)       # Oakvale -> Ivy Ruins -> Training (west gate)
road(R, [(-3, -116), (40, -112), (60, -96), (NX, NZ)], 6)                                   # Training (east gate) -> Neon Bazaar
road(R, [(NX, NZ), (118, -60), (124, -16)], 6)                                   # Bazaar -> Wild Grove (north path)
road(R, [(124, 52), (118, 76), (SX, SZ)], 6)                                     # Grove (south path) -> Skyport
road(R, [(SX, SZ), (60, 120), (30, 120)], 6)                                     # Skyport -> Research Lab (east door)
road(R, [(6, 120), (-40, 116), (QX + 24, QZ)], 6)                                # Lab (west door) -> Old Quarter (east street)
road(R, [(QX - 24, QZ), (-118, 60), (-121, -2)], 6)                              # Old Quarter (west street) -> Oakvale (south)
for (ax, az), (bx, bz) in [((-56, -56), (IX, IZ)), ((56, -56), (NX, NZ)), ((-56, 56), (QX, QZ - 24)), ((56, 56), (SX, SZ))]:
    road(R, [(ax, az), (bx, bz)], 5)                                             # Downtown corners -> each district

# ================================================================ world edge
E = group("Edge", W)
for i in range(70):   # (the pine ring that hid the old edge is gone; the random stream must still advance the same way)
    random.uniform(-0.03, 0.03); random.uniform(OLD_WORLD + 22, OLD_WORLD + 34)
    random.choice(["Pine_1","Pine_2","Pine_3","Pine_4","Pine_5"]); random.random(); random.uniform(1.4, 2.2)
BW = WORLD
for nm, (x, z, sx, sz) in {"N":(0,-BW,2*BW,1),"S":(0,BW,2*BW,1),"E":(BW,0,1,2*BW),"W":(-BW,0,1,2*BW)}.items():
    sid = sub(f"wall_{sx}_{sz}", f'[sub_resource type="BoxShape3D" id="ID"]\nsize = Vector3({sx}, 6, {sz})\n')
    nodes.append(f'[node name="Wall{nm}" type="StaticBody3D" parent="{E}"]\nposition = Vector3({x}, 3, {z})\n\n'
                 f'[node name="S" type="CollisionShape3D" parent="{E}/Wall{nm}"]\nshape = SubResource("{sid}")\n')

# ---------------------------------------------------------------- gathering & mining (M3)
RES = {k: v for k, v in json.load(open(os.path.join(P, "data/resources.json"))).items() if not k.startswith("_")}
BLOCKS = [k for k in json.load(open(os.path.join(P, "data/blocks.json"))) if not k.startswith("_")]
BLOCK_TILES = json.load(open(os.path.join(P, "data/blocks.json")))

def field(parent, kind, pts):
    """Resource field (scripts/resource_field.gd): pts = [(x, z), ...] in world space; yaw is random."""
    nm = uname("Field_" + kind)
    ys_ = [ground(x, z) if "HMAP" in globals() else 0 for x, z in pts]
    ps = ", ".join(f"{x:.2f}, {y:.2f}, {z:.2f}" for (x, z), y in zip(pts, ys_))
    ys = ", ".join(f"{random.random() * math.tau:.3f}" for _ in pts)
    nodes.append(f'[node name="{nm}" type="Node3D" parent="{parent}"]\nscript = ExtResource("{ext_id("scripts/resource_field.gd", "Script")}")\n'
                 f'kind = "{kind}"\nmodel_scene = ExtResource("{ext_id(RES[kind]["model"])}")\n'
                 f'points = PackedVector3Array({ps})\nyaws = PackedFloat32Array({ys})\n')

def cluster(cx, cz, n, r, keep_out=()):
    """n points around (cx, cz) within r, at least 2.6 m apart, avoiding keep_out circles [(x, z, r)]."""
    pts, tries = [], 0
    while len(pts) < n and tries < n * 60:
        tries += 1
        a = random.random() * math.tau; d = r * math.sqrt(random.random())
        x, z = cx + math.cos(a) * d, cz + math.sin(a) * d
        if all(math.hypot(x - px, z - pz) > 2.6 for px, pz in pts) and all(math.hypot(x - kx, z - kz) > kr for kx, kz, kr in keep_out):
            pts.append((x, z))
    return pts

# Pebble Hill Quarry: a block-mining hill between Oakvale and the Old Quarter, reached from the west spoke road.
QX0, QZ0, QSIZE = -82, 25, (24, 11, 24)
Qy = group("Quarry", W)
plane(Qy, "QuarryFloor", QX0, QZ0, 34, 34, "m_dirt", 0.011)
sign(Qy, "LAMACHAUR QUARRY", QX0, QZ0 - 16, 13)
tiles = ", ".join(f'ExtResource("{ext_id("assets/voxel/tiles/" + BLOCK_TILES[b]["tile"] + ".png", "Texture2D")}")' for b in BLOCKS)
nodes.append(f'[node name="Mine" type="Node3D" parent="{Qy}"]\nposition = Vector3({QX0 - QSIZE[0] // 2}, 0, {QZ0 - QSIZE[2] // 2})\n'
             f'script = ExtResource("{ext_id("scripts/mine.gd", "Script")}")\nmine_id = "pebble_hill"\n'
             f'size = Vector3i({QSIZE[0]}, {QSIZE[1]}, {QSIZE[2]})\nseed_value = 7\nentrance = Vector3i(0, 0, -1)\n'
             f'tiles = Array[Texture2D]([{tiles}])\n')
road(R, [(QX0 + 1, -22), (QX0 + 1, QZ0 - 12)], 5)        # west spoke road -> the tunnel mouth (north side)
hill = [(QX0, QZ0, 15)]
field(Qy, "rock", cluster(QX0, QZ0, 7, 20, hill + [(QX0 + 1, QZ0 - 18, 4)]))
field(Qy, "copper_vein", cluster(QX0 + 14, QZ0 + 12, 4, 6, hill))
field(Qy, "iron_vein", cluster(QX0 - 15, QZ0 + 14, 2, 4, hill))
for (dx, dz), nm, mdl, sc, hp in [((16, -8), "Pebbling", FL + "Goleling.gltf", 0.6, 120), ((-16, -4), "Rockpup", B + "Dog.gltf", 0.55, 70)]:
    monster(Qy, nm, QX0 + dx, QZ0 + dz, mdl, sc, hp, wander=5)

# Gathering spots: berries + herbs east of Oakvale, choppable trees between Downtown and the Grove, mushrooms in the Grove.
field(V, "berry_bush", cluster(VX + 22, VZ + 10, 6, 5))
field(V, "herb_patch", cluster(VX + 20, VZ - 30, 5, 4))
field(R, "tree", cluster(80, -6, 8, 9, [(80, 18, 6)]))
field(G, "mushroom", cluster(GX - 16, GZ + 17, 5, 4))
field(I, "rock", cluster(IX - 4, IZ + 20, 3, 4))

# ================================================================ outer lands
def blocked(x, z, pad=0.0):
    """Point is on a road, or in / near a zone."""
    for zx, zz, r in ZONE_DISCS:
        if math.hypot(x - zx, z - zz) < r + pad: return True
    for (ax, az), (bx, bz), w, _ in roads:
        dx, dz = bx - ax, bz - az; t = max(0, min(1, ((x - ax) * dx + (z - az) * dz) / (dx * dx + dz * dz)))
        if math.hypot(x - ax - dx * t, z - az - dz * t) < w / 2 + 2.5 + pad: return True
    return False

def sprinkle(parent, models, n, cx, cz, rmin, rmax, scale=(0.8, 1.3), collide=None, keep=()):
    """ring() with its own random stream."""
    done = tries = 0
    while done < n and tries < n * 40:
        tries += 1
        a = deco.random() * math.tau; r = math.sqrt(deco.uniform(rmin * rmin, rmax * rmax))
        x, z = cx + math.cos(a) * r, cz + math.sin(a) * r
        if any(math.hypot(x - kx, z - kz) < kr for kx, kz, kr in keep): continue
        if any(math.hypot(x - ax - (bx - ax) * t, z - az - (bz - az) * t) < w / 2 + 1.5
               for (ax, az), (bx, bz), w, _ in roads if min(ax, bx) - 9 < x < max(ax, bx) + 9 and min(az, bz) - 9 < z < max(az, bz) + 9
               for t in [max(0, min(1, ((x - ax) * (bx - ax) + (z - az) * (bz - az)) / ((bx - ax) ** 2 + (bz - az) ** 2)))]): continue
        place(parent, deco.choice(models), x, z, deco.random() * math.tau, scale=round(deco.uniform(*scale), 2), collide=collide)
        done += 1

def folk(parent, name, x, z, yaw, look, lines, route=(), clip="Idle"):
    """Resident (scripts/townsfolk.gd). look: index into LOOKS."""
    parts, tex, hair = LOOKS[look]
    ps = ", ".join(f'ExtResource("{ext_id(p)}")' for p in parts)
    q = lambda t: t.replace('"', '\\"')
    s = (f'[node name="Folk_{name.split()[-1]}" type="Node3D" parent="{parent}"]\nposition = {f3((x, 0.03, z))}\nrotation = Vector3(0, {yaw:.5f}, 0)\n'
         f'script = ExtResource("{ext_id("scripts/townsfolk.gd", "Script")}")\ndisplay_name = "{name}"\nmodel_scene = ExtResource("{ext_id(UAL)}")\n'
         f'parts = Array[PackedScene]([{ps}])\nhair_color = Color({hair[0]}, {hair[1]}, {hair[2]}, 1)\nclip = "{clip}"\n'
         f'lines = Array[String]([{", ".join(chr(34) + q(t) + chr(34) for t in lines)}])\n')
    if tex: s += f'outfit_tex = ExtResource("{ext_id(tex, "Texture2D")}")\n'
    if route: s += "route = PackedVector3Array(" + ", ".join(f"{rx:.2f}, {base_y(parent) + 0.03:.2f}, {rz:.2f}" for rx, rz in route) + ")\n"
    nodes.append(s)

MH, FH = CHR + "Superhero_Male_Head.gltf", CHR + "Superhero_Female_Head.gltf"
MP, FPZ, FR = OUT + "Male_Peasant.gltf", OUT + "Female_Peasant.gltf", OUT + "Female_Ranger.gltf"
P2, R3 = OUT + "T_Peasant_2_BaseColor.png", OUT + "T_Ranger_3_BaseColor.png"
LOOKS = [([MH, CHR + "Hair_SimpleParted.gltf", MP], None, (0.42, 0.28, 0.14)), ([FH, CHR + "Hair_Long.gltf", FPZ], None, (0.18, 0.1, 0.06)),
         ([MH, CHR + "Hair_Buzzed.gltf", CHR + "Hair_Beard.gltf", MP], P2, (0.55, 0.53, 0.5)), ([FH, CHR + "Hair_Buns.gltf", FR], None, (0.62, 0.42, 0.2)),
         ([FH, CHR + "Hair_Long.gltf", FR], R3, (0.7, 0.3, 0.14)), ([MH, CHR + "Hair_Buzzed.gltf", MP], P2, (0.1, 0.08, 0.07))]

UX, UZ = 40, -205          # Uptown
HX, HZ = -210, -122        # Abbey Hollow
MX, MZ = -205, 76          # Mirror Lake
OX, OZ = -35, 212          # Stonefields
RX, RZ = 212, 112          # Reactor Flats
ZONE_DISCS = [(0, 0, 80), (VX, VZ, 34), (TX, TZ, 22), (GX, GZ, 36), (LX, LZ, 20), (IX, IZ, 32), (NX, NZ, 34), (QX, QZ, 30), (SX, SZ, 32), (QX0, QZ0, 24),
              (UX, UZ, 52), (HX, HZ, 36), (MX, MZ, 50), (OX, OZ, 34), (RX, RZ, 34)]

# spokes to the outer lands, then the loop that joins them
road(R, [(-18, -130), (-20, -165), (-14, UZ)], 6)
road(R, [(60, -96), (57, -150), (57, UZ + 4)], 6)
road(R, [(-120, -64), (-160, -92), (HX + 14, HZ + 4)], 6)
road(R, [(-118, 60), (-150, 56), (-164, 76)], 5)
road(R, [(-164, 76), (-166, 52), (-186, 40), (MX - 18, 40), (-244, 52)], 5)
road(R, [(-40, 116), (-46, 150), (OX, OZ - 16)], 6)
road(R, [(118, 76), (160, 92), (RX - 14, RZ)], 6)
road(R, [(-244, 52), (-248, -30), (HX - 14, HZ + 18), (HX, HZ)], 5)
road(R, [(HX + 6, HZ - 16), (-128, -200), (UX - 52, UZ)], 6)
road(R, [(UX + 52, UZ), (178, -160), (206, -40), (RX, RZ - 16)], 6)
road(R, [(RX - 6, RZ + 16), (150, 200), (40, 216), (OX + 24, OZ - 8)], 6)
road(R, [(OX - 24, OZ - 8), (-140, 188), (-172, 118), (-164, 76)], 6)

# ---------------------------------------------------------------- UPTOWN (N): avenue of tall brick houses, wet asphalt
U = group("Uptown", W)
paint_rect("B", UX, UZ, 104, 17)
paint_rect("B", 57, UZ + 20, 9, 34)
sign(U, "KATHGODAM", UX - 44, UZ - 10, 10)
building(U, CITY + "Building_Large_2.gltf", UX - 32, UZ - 19, 0.0, "library", dict(coins=80, xp=30))
building(U, CITY + "Building_Medium_2_001.gltf", UX - 6, UZ - 17, 0.0, "cafe")
building(U, CITY + "Building_Large_2.gltf", UX + 21, UZ - 19, 0.0, "office", dict(coins=110, xp=40))
building(U, CITY + "Building_Small_1.gltf", UX - 30, UZ + 19, math.pi, "workshop")
building(U, CITY + "Building_Medium_2_001.gltf", UX - 4, UZ + 17, math.pi, "library")
building(U, CITY + "Building_Small_1.gltf", UX + 34, UZ + 19, math.pi, "cafe", dict(coins=70, xp=25))
for x in range(-46, 50, 16):
    for dz in (-7.6, 7.6):
        lamp(U, UX + x, UZ + dz)
for x in (-22, 0, 22, 44):
    place(U, CITY + "Decal_Crosswalk.gltf", UX + x, UZ, math.pi / 2, y=0.03)
for x in range(-44, 48, 6):
    place(U, CITY + "Decal_BrokenLine_Straight.gltf", UX + x, UZ, math.pi / 2, y=0.025)
for x, dz in [(-38, 6.6), (-14, -6.6), (10, 6.6), (32, -6.6)]:
    place(U, CITY + "Sidewalk_Planter.gltf", UX + x, UZ + dz, collide="box")
    place(U, FP + "Bench.gltf", UX + x + 3, UZ + dz, 0 if dz < 0 else math.pi, collide="box")
for x in (-28, 4, 38):
    place(U, CITY + "Prop_ManholeCover.gltf", UX + x, UZ + 2.6, y=0.02)
for (dx, dz), nm, mdl, sc, hp in [((-36, 2), "Night Ninja", BG + "Ninja.gltf", 0.65, 230), ((-12, -2), "Boulevard Birb", BG + "Birb.gltf", 0.6, 160), ((10, 2), "Grand Wizard", B + "Wizard.gltf", 0.7, 240),
                                  ((28, -2), "Gutter Demon", BG + "BlueDemon.gltf", 0.65, 260), ((46, 2), "Penthouse Alpaca", FL + "Alpaking_Evolved.gltf", 0.65, 220)]:
    monster(U, nm, UX + dx, UZ + dz, mdl, sc, hp, wander=6, speed=2.4)

# ---------------------------------------------------------------- ABBEY HOLLOW (NW): a hamlet the forest is taking back
H_ = group("Hollow", W)
paint_disc("A", HX, HZ, 36); paint_disc("G", HX, HZ, 11)
road_disc = [(HX + math.cos(a) * 18, HZ + math.sin(a) * 18) for a in [k / 24 * math.tau for k in range(25)]]
sign(H_, "FATEHPUR HOLLOW", HX, HZ + 14, 9)
house(HX, HZ - 26, 8, 12, 0.0, "brick", H_, dict(coins=90, xp=35))
for ang, w, d, st in [(0.55, 6, 8, "plaster"), (2.6, 6, 6, "brick"), (3.55, 8, 8, "plaster"), (5.75, 6, 6, "plaster")]:
    x, z = HX + math.cos(ang) * 22, HZ + math.sin(ang) * 22
    house(x, z, w, d, facing(HX, HZ, x, z), st, H_)
for a in (0.0, 1.57, 3.0, 4.2, 5.2):
    lamp(H_, HX + math.cos(a) * 11.5, HZ + math.sin(a) * 11.5)
place(H_, FP + "Cauldron.gltf", HX, HZ, 0, scale=2.2, collide="box")          # village fire pit
light(H_, HX, 2.2, HZ, (1, 0.5, 0.2), 3.0, 12.0)
for a in (0.7, 2.2, 3.9, 5.5):
    x, z = HX + math.cos(a) * 4.2, HZ + math.sin(a) * 4.2
    place(H_, FP + "Bench.gltf", x, z, facing(HX, HZ, x, z), collide="box")
for k in range(9):                                                              # graveyard behind the abbey
    x, z = HX - 9 + (k % 3) * 2.4 - 6, HZ - 24 + (k // 3) * 2.4
    place(H_, CITY + "Prop_Bollard.gltf" if k % 4 == 1 else MED + "Prop_Brick1.gltf", x, z, deco.random() * 0.4, scale=1.3)
sprinkle(H_, [NAT + m + ".gltf" for m in ("TwistedTree_1", "TwistedTree_2", "TwistedTree_4", "DeadTree_1", "DeadTree_2")], 16, HX, HZ, 26, 36, collide=(0.8, 4, 0.8, 0, 2, 0), keep=[(HX, HZ - 26, 11)])
sprinkle(H_, [NAT + m + ".gltf" for m in ("Fern_1", "Mushroom_Common", "Mushroom_Laetiporus", "Bush_Common", "Rock_Medium_2")], 26, HX, HZ, 13, 34, keep=[(HX, HZ - 26, 9)])
for (dx, dz), nm, mdl, sc, hp in [((6, 5), "Lantern Ghost", FL + "Ghost.gltf", 0.6, 150), ((-7, 4), "Grave Orc", BG + "Orc_Skull.gltf", 0.62, 210), ((3, -11), "Hollow Shaman", BG + "Tribal.gltf", 0.65, 200),
                                  ((-12, -8), "Mothling", FL + "Hywirl.gltf", 0.55, 130), ((13, -6), "Old Mushnub", B + "Mushnub_Evolved.gltf", 0.6, 190)]:
    monster(H_, nm, HX + dx, HZ + dz, mdl, sc, hp, wander=6, speed=2.3)

# ---------------------------------------------------------------- MIRROR LAKE (W): still water, a pier, two cabins
K_ = group("Lake", W)
LRX, LRZ = 34, 27
paint_disc("A", MX, MZ, 50, 44); paint_disc("R", MX, MZ, LRX + 2.5, LRZ + 2.5)
sign(K_, "KAMALWAGANJA LAKE", MX + 38, MZ + 8, 8)
wm = sub("water_mat", f'[sub_resource type="ShaderMaterial" id="ID"]\nshader = ExtResource("{ext_id("shaders/water.gdshader", "Shader")}")\n'
         f'shader_parameter/detail = ExtResource("{ext_id("assets/generated/detail.png", "Texture2D")}")\nshader_parameter/radius = Vector2(1, 1)\n')
wmesh = sub("water_mesh", f'[sub_resource type="CylinderMesh" id="ID"]\nmaterial = SubResource("{wm}")\ntop_radius = 1.0\nbottom_radius = 1.0\nheight = 0.02\nradial_segments = 72\nrings = 1\ncap_bottom = false\n')
nodes.append(f'[node name="Water" type="MeshInstance3D" parent="{K_}" groups=["water"]]\nposition = {f3((MX, 0.05, MZ))}\nscale = Vector3({LRX}, 1, {LRZ})\nmesh = SubResource("{wmesh}")\ncast_shadow = 0\n')
PX0, PX1 = MX + LRX - 14, MX + LRX + 2                       # pier, along x at the lake's middle
for k in range(40):                                            # shoreline: creatures and people stay out, the camera doesn't care (layer 3)
    a = (k + 0.5) / 40 * math.tau; x, z = MX + math.cos(a) * (LRX - 1.2), MZ + math.sin(a) * (LRZ - 1.2)
    if x > MX and abs(z - MZ) < 2.6: continue
    a2 = math.atan2(math.sin(a) * LRX, math.cos(a) * LRZ)      # normal of the ellipse
    solid(K_, uname("Shore"), x, 1, z, 0.5, 2, 5.4, -a2, layer=4)
for i in range(8):
    for j in (-1, 1):
        place(K_, MED + "Floor_WoodDark.gltf", PX0 + 1 + i * 2, MZ + j * 1.0, y=0.12)
for i in range(5):
    for j in (-2.05, 2.05):
        box(K_, "Pile", PX0 + 0.2 + i * 3.6, 0.3, MZ + j, 0.22, 1.1, 0.22, "m_wood", collide=False)
for j in (-2.1, 2.1):
    solid(K_, uname("PierEdge"), (PX0 + PX1) / 2, 1, MZ + j, PX1 - PX0, 2, 0.2, layer=4)
solid(K_, uname("PierEdge"), PX0, 1, MZ, 0.2, 2, 4.2, layer=4)
place(K_, FP + "Barrel.gltf", PX0 + 1, MZ - 1.4, y=0.12); place(K_, FP + "Bucket_Wooden_1.gltf", PX0 + 2.1, MZ - 1.5, y=0.12)
house(MX - 16, MZ - 48, 6, 6, 0.0, "plaster", K_); house(MX + 14, MZ - 48, 6, 8, 0.0, "brick", K_, dict(coins=60, xp=25))
lamp(K_, PX1 + 1.5, MZ - 3); lamp(K_, MX - 11, MZ - 41); lamp(K_, MX + 19, MZ - 42); lamp(K_, MX + 1, MZ - 41)
sprinkle(K_, [NAT + m + ".gltf" for m in ("CommonTree_1", "CommonTree_3", "CommonTree_5", "Pine_2")], 20, MX, MZ, 42, 54, collide=(0.8, 4, 0.8, 0, 2, 0), keep=[(MX, MZ - 46, 24), (MX + 38, MZ, 10)])
sprinkle(K_, [NAT + m + ".gltf" for m in ("Plant_7_Big", "Bush_Common_Flowers", "Fern_1", "Rock_Medium_1", "Flower_4_Group", "Grass_Wispy_Tall")], 40, MX, MZ, 37, 46, keep=[(MX, MZ - 46, 20), (MX + 38, MZ, 6)])
for k in range(26):                                            # stones along the waterline
    a = deco.random() * math.tau
    if math.cos(a) > 0.93: continue
    place(K_, NAT + deco.choice(["Rock_Medium_1", "Rock_Medium_2", "Rock_Medium_3"]) + ".gltf", MX + math.cos(a) * (LRX - 0.3), MZ + math.sin(a) * (LRZ - 0.3), deco.random() * 6, y=-0.1, scale=round(deco.uniform(0.35, 0.8), 2))
for (dx, dz), nm, mdl, sc, hp in [((40, -8), "Reed Frog", BG + "Frog.gltf", 0.6, 120), ((-30, -30), "Lakefin", B + "Fish.gltf", 0.6, 90), ((26, -30), "Shore Bunny", BG + "Bunny.gltf", 0.5, 100), ((-4, -34), "Drizzle Glub", FL + "Glub.gltf", 0.55, 110)]:
    monster(K_, nm, MX + dx, MZ + dz, mdl, sc, hp, wander=4)

# ---------------------------------------------------------------- STONEFIELDS (S): boulders and a deeper mine
O_ = group("Stonefields", W)
paint_disc("R", OX, OZ - 4, 30, 26)
sign(O_, "GAULA STONEYARDS", OX, OZ - 18, 11)
MS = (26, 13, 26)
nodes.append(f'[node name="Mine2" type="Node3D" parent="{O_}"]\nposition = Vector3({OX - MS[0] // 2}, 0, {OZ - 2})\n'
             f'script = ExtResource("{ext_id("scripts/mine.gd", "Script")}")\nmine_id = "stonefields"\nsize = Vector3i({MS[0]}, {MS[1]}, {MS[2]})\nseed_value = 23\nentrance = Vector3i(0, 0, -1)\n'
             f'tiles = Array[Texture2D]([{tiles}])\n')
hill2 = [(OX, OZ + 11, 17), (OX, OZ - 12, 5)]
sprinkle(O_, [NAT + m + ".gltf" for m in ("Rock_Medium_1", "Rock_Medium_2", "Rock_Medium_3")], 16, OX, OZ, 17, 32, scale=(2.0, 3.6), collide=(1.7, 2.0, 1.7, 0, 0.8, 0), keep=hill2)
sprinkle(O_, [NAT + m + ".gltf" for m in ("DeadTree_1", "DeadTree_3", "Rock_Medium_2", "Bush_Common")], 14, OX, OZ, 18, 34, keep=hill2)
_st = random.getstate(); random.seed(99)
field(O_, "rock", cluster(OX - 20, OZ - 10, 6, 8, hill2)); field(O_, "iron_vein", cluster(OX + 20, OZ - 6, 5, 7, hill2)); field(O_, "copper_vein", cluster(OX + 21, OZ + 14, 4, 6, hill2))
random.setstate(_st)
for (dx, dz), nm, mdl, sc, hp in [((-15, -14), "Cragling", FL + "Goleling_Evolved.gltf", 0.65, 230), ((14, -13), "Rubble Dino", BG + "Dino.gltf", 0.65, 210), ((22, 4), "Dust Cactoro", BG + "Cactoro.gltf", 0.6, 180), ((-23, 6), "Quarry Yeti", BG + "Yeti.gltf", 0.65, 240)]:
    monster(O_, nm, OX + dx, OZ + dz, mdl, sc, hp, wander=5, speed=2.3)

# ---------------------------------------------------------------- REACTOR FLATS (E): three sci-fi halls around a glowing core
F_ = group("Reactor", W)
paint_disc("B", RX, RZ, 27)
sign(F_, "GAULAPAR POWER FLATS", RX - 6, RZ - 15, 11)
sci_hall(F_, RX, RZ - 26 + 1, 5, 3, [("S", 2)], [("Prop_Computer", -7, -4.4, 0.0), ("Prop_Computer", -4.5, -4.4, 0.0), ("Prop_Computer", 6, -4.4, 0.0), ("Prop_Crate3", 8, 2, 0.3), ("Prop_Barrel_Large", -8, 3.5, 0), ("Prop_ItemHolder", 0, -3.5, 0)],
         dict(coins=120, xp=45, dx=8, dz=-3.5, yaw=-1.57))
sci_hall(F_, RX + 21, RZ + 10, 3, 4, [("W", 1)], [("Prop_Computer", 4, -5.5, 0.0), ("Prop_Chest", -3.5, 6, math.pi), ("Prop_Crate4", 4, 5.5, 0.4), ("Prop_Fan_Small", 4.6, 0, -1.57)])
sci_hall(F_, RX - 14, RZ + 19, 4, 3, [("N", 2)], [("Prop_Computer", -5, 4.2, math.pi), ("Prop_AccessPoint", 0, 4.2, math.pi), ("Prop_Barrel_Large", 6, 4, 0), ("Prop_Crate3", -6, -3.5, 0.2)])
core = sub("core_mesh", '[sub_resource type="SphereMesh" id="ID"]\nmaterial = SubResource("m_neon")\nradius = 1.3\nheight = 2.6\n')
place(F_, SCI + "Platforms/Platform_Round1.gltf", RX, RZ, y=0.04, scale=1.6)
ERAS.setdefault(3, []).append(F_ + "/Core")
nodes.append(f'[node name="Core" type="MeshInstance3D" parent="{F_}"]\nposition = {f3((RX, 3.4, RZ))}\nmesh = SubResource("{core}")\n')
light(F_, RX, 3.4, RZ, (0.35, 0.85, 1), 5.0, 20.0)
for k in range(6):
    a = k / 6 * math.tau; x, z = RX + math.cos(a) * 3.4, RZ + math.sin(a) * 3.4
    place(F_, SCI + "Columns/" + ("Column_Astra" if k % 2 else "Column_Pipes") + ".gltf", x, z, facing(RX, RZ, x, z), collide=(0.8, 4, 0.8, 0, 2, 0))
for k in range(8):
    a = k / 8 * math.tau + 0.2; lamp(F_, RX + math.cos(a) * 13, RZ + math.sin(a) * 13, "m_neon", (0.4, 0.85, 1))
for dx, dz, m in [(8, -8, "Prop_Crate3"), (9.5, -7, "Prop_Crate4"), (-9, -6, "Prop_Barrel_Large"), (-8, 7, "Prop_Vent_Big"), (9, 9, "Prop_Crate4")]:
    place(F_, SCI + "Props/" + m + ".gltf", RX + dx, RZ + dz, deco.random(), y=0.03, collide="box" if "Vent" not in m else None)
for (dx, dz), nm, mdl, sc, hp in [((8, 3), "Core Demon", BG + "Demon.gltf", 0.7, 290), ((-9, 2), "Volt Squidle", FL + "Squidle.gltf", 0.65, 200), ((3, -10), "Meltdown Orc", BG + "Orc.gltf", 0.68, 270),
                                  ((0, 11), "Isotope Blob", B + "GreenSpikyBlob.gltf", 0.75, 220), ((-14, -9), "Drone Armabee", FL + "Armabee_Evolved.gltf", 0.6, 210)]:
    monster(F_, nm, RX + dx, RZ + dz, mdl, sc, hp, wander=5, speed=2.5)

# ---------------------------------------------------------------- lamps and residents of the older zones
for x, z in [(13, 13), (-13, -13), (13, -13), (-13, 13), (18, 40), (-18, -40), (40, 18), (-40, -18), (18, -30), (-18, 30), (-50, 18), (50, -18)]:
    lamp(D, x, z)
for dx, dz in [(12, -5), (12, 6), (-3, -13), (-3, 13), (-13, 1)]: lamp(V, VX + dx, VZ + dz)
for dx, dz in [(-5.6, -12), (5.6, 12), (-12, 5.6), (12, -5.6)]: lamp(Q, QX + dx, QZ + dz)
for dx, dz in [(-12, -12), (12, -12), (12, 12), (-12, 12)]: lamp(N, NX + dx, NZ + dz, "m_neon", (0.4, 0.85, 1))
folk(D, "Officer Dale", 9, 7, 0, 5, ["Evening. Every building on this block is open now: just walk up to the door.", "The stairs inside go up to the lofts. People leave all sorts of things up there."], [(9, 7), (9, -9), (-9, -9), (-9, 9)])
folk(D, "Courier Mina", -20, 24, 0, 1, ["I run parcels up to Kathgodam, north past the Panchakki Akhara. Bring a strong team, it's rough up there.", "The outer road goes all the way around: Kathgodam, Gaulapar, the stoneyards, Kamalwaganja Lake, Fatehpur. Beyond that the real road trips start: Nainital, Bhimtal, Motahaldu, Lalkuan."], [(-20, 20), (20, 20), (20, 16), (-20, 16)])
folk(V, "Granny Wren", VX + 4.5, VZ - 7.4, 2.6, 1, ["Clucky and Bok follow anyone who smells of berries, dear.", "My door's always open. Mind the cauldron."])
folk(V, "Farmer Odo", VX - 2, VZ + 2, 0, 2, ["Road west of here leads round to Kamalwaganja Lake. Prettiest water you ever saw.", "Berries to the east, herbs to the north."], [(VX + 2, VZ + 8), (VX + 2, VZ - 8), (VX - 3, VZ - 8), (VX - 3, VZ + 8)])
folk(V, "Little Pip", VX + 10, VZ + 7, 3.6, 0, ["Watch this!", "Barkley taught me this one."], clip="Dance")
folk(T, "Coach Bram", TX - 1, TZ + 9, math.pi, 2, ["Hold Shift to sprint. You can strike while you run, too.", "Watch for the red mark, roll through it, then punish."])
folk(Q, "Scholar Ines", QX + 2.6, QZ - 5, 0, 3, ["Brick outside, marble inside. They polish the floors so well you can see yourself."], [(QX + 2.6, QZ - 14), (QX + 2.6, QZ + 14)])
folk(U, "Doorman Ellis", UX - 2, UZ - 8.6, 0, 5, ["Library to the west, cafe right here, offices to the east. No creatures indoors, please.", "It rains so much up here the street's a mirror."])
folk(U, "Madame Corin", UX - 20, UZ + 5, 0, 4, ["The library loft has a chest nobody has claimed."], [(UX - 24, UZ + 5.5), (UX + 24, UZ + 5.5)])
folk(H_, "Brother Aldous", HX - 2, HZ - 14, 0.2, 2, ["The abbey stands open. Little else here is so welcoming.", "Lights move in the graveyard after dusk."])
folk(K_, "Fisher Tam", PX0 + 1.2, MZ + 0.4, -math.pi / 2, 0, ["Shh. The lake's listening.", "I don't catch them. We just talk."], clip="Sitting_Idle")
folk(F_, "Engineer Sol", RX - 6, RZ - 11, 0.4, 4, ["The core's stable. Stable-ish.", "Don't let the demon near the coolant."])

# ---------------------------------------------------------------- forest and boulders between the zones
WL = group("Wilds", W)
def wild(models, n, scale, collide, pad):
    done = tries = 0
    while done < n and tries < n * 60:
        tries += 1
        x, z = deco.uniform(-OLD_WORLD - 14, OLD_WORLD + 14), deco.uniform(-OLD_WORLD - 14, OLD_WORLD + 14)
        # clumps: only where a slow wave is high, so there are groves and clearings
        if math.sin(x * 0.041 + 1.3) * math.cos(z * 0.036 - 0.6) + math.sin((x + z) * 0.019) * 0.6 < deco.uniform(-0.5, 0.7): continue
        if blocked(x, z, pad): continue
        if TR.line1(x, z, TR.GAULA) < 15 or TR.line1(x, z, TR.SUKHI) < 9: done += 1; continue
        place(WL, NAT + deco.choice(models) + ".gltf", x, z, deco.random() * math.tau, scale=round(deco.uniform(*scale), 2), collide=collide)
        done += 1
wild(["Pine_1", "Pine_2", "Pine_3", "Pine_4", "Pine_5"], 130, (1.0, 1.9), (0.7, 4, 0.7, 0, 2, 0), 1)
wild(["CommonTree_1", "CommonTree_2", "CommonTree_3", "CommonTree_4", "CommonTree_5"], 120, (0.9, 1.5), (0.8, 4, 0.8, 0, 2, 0), 1)
wild(["Rock_Medium_1", "Rock_Medium_2", "Rock_Medium_3"], 50, (0.7, 2.2), (1.7, 1.6, 1.7, 0, 0.7, 0), 0)
wild(["Bush_Common", "Bush_Common_Flowers", "Fern_1", "Plant_1_Big", "Flower_3_Group", "Flower_4_Group"], 130, (0.8, 1.5), None, -1)

exec(compile(open(os.path.join(P, "tools/outer_world.py"), encoding="utf8").read(), "outer_world.py", "exec"))

def save_splat():
    t = Image.new("L", (SPLAT, SPLAT), 0); d = ImageDraw.Draw(t)      # roads go under the painted plazas
    for (ax, az), (bx, bz), w, m in roads:
        r = w / 2 / SPLAT_M * SPLAT; d.line([px(ax, az), px(bx, bz)], fill=255, width=round(2 * r))
        for q in ((ax, az), (bx, bz)):
            c = px(*q); d.ellipse([c[0] - r, c[1] - r, c[0] + r, c[1] + r], fill=255)
    mask = (np.asarray(t) > 0) & (np.asarray(paint["G"]) == 0) & (np.asarray(paint["B"]) == 0)
    paint["R"] = Image.fromarray(np.where(mask, 255, np.asarray(paint["R"])).astype(np.uint8))
    out = [paint[c].filter(ImageFilter.GaussianBlur(5 if c == "A" else 1.3)) for c in "RGBA"]
    os.makedirs(os.path.join(P, "assets/generated"), exist_ok=True)
    Image.merge("RGBA", out).save(os.path.join(P, "assets/generated/splat.png"), compress_level=6)

# ---------------------------------------------------------------- Alphas (data/alphas.json)
ALPHAS = {k: v for k, v in json.load(open(os.path.join(P, "data/alphas.json"))).items() if not k.startswith("_")}
CREATURES = json.load(open(os.path.join(P, "data/creatures.json")))
ZONE_NODE = {"Grove": G, "Skyport": SP, "Ruins": I, "Lab": L}
for i, m in enumerate(monsters):                 # bosses that are their zone's Alpha
    a = ALPHAS.get(m[0].split("/")[-1])
    if a and m[1] == a["name"]:
        monsters[i] = m[:-1] + (a["drop"],)
for zone, a in ALPHAS.items():                   # Alphas that aren't existing bosses get placed here
    if "pos" not in a:
        continue
    c = CREATURES[a["species"]]
    monster(ZONE_NODE[zone], a["name"], a["pos"][0], a["pos"][1], c["model"], c["scale"], a.get("hp", c["hp"] * 2),
            wander=4, speed=c["speed"], aggressive=True, alpha=a["drop"])
assert sum(1 for m in monsters if m[-1]) == len(ALPHAS), "an Alpha in data/alphas.json was not placed"

# ---------------------------------------------------------------- write scene
mon_nodes = emit_monsters()
ext_id("scenes/player.tscn"); ext_id("scripts/hud.gd", "Script"); ext_id("scripts/intro_camera.gd", "Script")
ext_id("scripts/game.gd", "Script")
sub("capsule_mesh", '[sub_resource type="CapsuleMesh" id="ID"]\n')
sub("floor_shape", '[sub_resource type="BoxShape3D" id="ID"]\nsize = Vector3(1400, 1, 1400)\n')
GROUND_SH, GRASS_SH, SKY_SH = (ext_id(f"shaders/{n}.gdshader", "Shader") for n in ("ground", "grass", "sky"))
SPLAT_T, DETAIL, COBBLE, LAND_T = (ext_id(f"assets/generated/{n}.png", "Texture2D") for n in ("splat", "detail", "cobble", "land"))
GRASS_GD, GFX = ext_id("scripts/grass_field.gd", "Script"), ext_id("scripts/graphics.gd", "Script")
save_splat()
hdr = "\n".join(f'[ext_resource type="{t}" path="res://{r}" id="{rid}"]' for rid, r, t in ext)
subtxt = "\n".join(b.replace('id="ID"', f'id="{sid}"') for sid, b in subs)
scene = f'''[gd_scene load_steps={len(ext)+len(subs)+4} format=3]

{hdr}

{subtxt}
[sub_resource type="ShaderMaterial" id="sky_mat"]
shader = ExtResource("{SKY_SH}")
shader_parameter/detail = ExtResource("{DETAIL}")

[sub_resource type="Sky" id="sky"]
sky_material = SubResource("sky_mat")
radiance_size = 3

[sub_resource type="Environment" id="env"]
background_mode = 2
sky = SubResource("sky")
ambient_light_source = 3
ambient_light_sky_contribution = 1.0
ambient_light_energy = 1.3
tonemap_mode = 3
tonemap_exposure = 1.05
tonemap_white = 6.0
glow_enabled = true
glow_intensity = 0.55
glow_bloom = 0.02
glow_hdr_threshold = 1.1
fog_enabled = true
fog_light_color = Color(0.80, 0.72, 0.64, 1)
fog_light_energy = 0.8
fog_sun_scatter = 0.18
fog_density = 0.0022
fog_sky_affect = 0.0
adjustment_enabled = true
adjustment_contrast = 1.04
adjustment_saturation = 1.08

[sub_resource type="ShaderMaterial" id="ground_mat"]
shader = ExtResource("{GROUND_SH}")
shader_parameter/splat = ExtResource("{SPLAT_T}")
shader_parameter/detail = ExtResource("{DETAIL}")
shader_parameter/cobble = ExtResource("{COBBLE}")
shader_parameter/splat_size = {SPLAT_M}
shader_parameter/land = ExtResource("{LAND_T}")

[sub_resource type="PlaneMesh" id="ground_mesh"]
material = SubResource("ground_mat")
size = Vector2(3000, 3000)
subdivide_width = 40
subdivide_depth = 40

[sub_resource type="ShaderMaterial" id="grass_mat"]
shader = ExtResource("{GRASS_SH}")
shader_parameter/splat = ExtResource("{SPLAT_T}")
shader_parameter/detail = ExtResource("{DETAIL}")
shader_parameter/splat_size = {SPLAT_M}
shader_parameter/land = ExtResource("{LAND_T}")

[node name="Arena" type="Node3D"]

[node name="WorldEnvironment" type="WorldEnvironment" parent="."]
environment = SubResource("env")

[node name="Sun" type="DirectionalLight3D" parent="."]
rotation = Vector3(-0.52, 0.75, 0)
light_color = Color(1, 0.84, 0.64, 1)
light_energy = 1.7
shadow_enabled = true
directional_shadow_max_distance = 90.0

[node name="Ground" type="MeshInstance3D" parent="."]
mesh = SubResource("ground_mesh")
cast_shadow = 0

[node name="GrassField" type="MultiMeshInstance3D" parent="."]
material_override = SubResource("grass_mat")
script = ExtResource("{GRASS_GD}")

[node name="Floor" type="StaticBody3D" parent="."]

[node name="S" type="CollisionShape3D" parent="Floor"]
position = Vector3(0, -0.5, 0)
shape = SubResource("floor_shape")

{chr(10).join(nodes)}
{mon_nodes}[node name="Player" parent="." instance=ExtResource("{ext_id("scenes/player.tscn")}")]
position = Vector3(0, 1.1, 0)

[node name="Graphics" type="Node" parent="."]
script = ExtResource("{GFX}")
grass_material = SubResource("grass_mat")

[node name="HUD" type="CanvasLayer" parent="." node_paths=PackedStringArray("player")]
script = ExtResource("{ext_id("scripts/hud.gd", "Script")}")
player = NodePath("../Player")

[node name="IntroCamera" type="Camera3D" parent="." node_paths=PackedStringArray("player", "hud")]
script = ExtResource("{ext_id("scripts/intro_camera.gd", "Script")}")
player = NodePath("../Player")
hud = NodePath("../HUD")

[node name="Game" type="Node" parent="."]
script = ExtResource("{ext_id("scripts/game.gd", "Script")}")
'''
open(os.path.join(P, "scenes/arena.tscn"), "w").write(scene)
print(f"ok: {len(nodes)} world nodes, {len(monsters)} monsters, {len(ext)} resources, {len(subs)} sub-resources")
