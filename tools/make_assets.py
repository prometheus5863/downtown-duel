"""Writes data/assets.json: every model people can own, measured from its glTF, with what it's made of, the ages it
belongs to, how many years it lasts, and who it appeals to. The simulation (scripts/sim/homes.gd) lets families choose
from this list; scripts/yards.gd shows what they chose.   Run: python tools/make_assets.py .
One row per asset:  id: (file, name, need, (outgoing, imaginative, head, orderly), jobs, materials, years, (first age, last age), most, spot)
  need  = comfort | company | work | beauty | meaning | food
  the four numbers are the pull on each side of the personality, -1..1 (outgoing = E, imaginative = N, head = T, orderly = J)
  spot  = front (by the path) | back | side | edge (along the fence line) | top (stands on a table) | tree"""
import json, os, sys
import numpy as np
P = sys.argv[1] if len(sys.argv) > 1 else "."
F, N, M = "assets/fantasy-props/Exports/glTF/", "assets/stylized-nature/glTF/", "assets/medieval-village/Medieval Village MegaKit[Standard]/glTF/"
C, S = "assets/city/Exports/glTF (Godot)/", "assets/modular-sci-fi/Modular SciFi MegaKit[Standard]/glTF/Props/"
W = lambda n: {"wood": n}
A = {
# --- sitting, eating, being together
"bench": (F+"Bench", "Bench", "company", (.7, 0, -.4, 0), [], W(3), 25, (0, 9), 2, "front"),
"stool": (F+"Stool", "Stool", "comfort", (0, -.3, 0, 0), [], W(1), 15, (0, 9), 3, "front"),
"chair": (F+"Chair_1", "Chair", "comfort", (-.2, 0, 0, .3), [], W(2), 25, (0, 9), 3, "side"),
"table": (F+"Table_Large", "Long Table", "company", (.9, 0, -.5, .2), [], W(5), 40, (0, 9), 1, "front"),
"bed": (F+"Bed_Twin1", "Rope Bed", "comfort", (-.3, 0, -.2, 0), [], {"wood": 3, "cloth": 1}, 20, (0, 9), 2, "back"),
"bed2": (F+"Bed_Twin2", "Quilted Bed", "comfort", (-.3, 0, -.4, .4), [], {"wood": 3, "cloth": 2}, 22, (1, 9), 1, "back"),
"mug": (F+"Mug", "Mug", "company", (.5, 0, 0, -.2), [], W(.4), 4, (0, 9), 3, "top"),
"plate": (F+"Table_Plate", "Plate", "food", (.2, -.2, 0, .3), [], W(.4), 6, (0, 9), 2, "top"),
"bottle": (F+"Bottle_1", "Bottle", "company", (.6, 0, 0, -.7), [], {"stone": .5}, 3, (0, 9), 2, "top"),
"chalice": (F+"Chalice", "Silver Cup", "beauty", (.2, 0, 0, .3), [], {"silver_ore": .6}, 120, (0, 9), 1, "top"),
# --- light
"candle": (F+"Candle_1", "Candle", "comfort", (-.4, .2, -.2, 0), [], {"honey": .4}, 1, (0, 3), 2, "top"),
"candlestick": (F+"CandleStick", "Candlestick", "beauty", (-.3, .3, 0, .3), [], {"iron_ore": .5}, 60, (0, 4), 1, "top"),
"candlestick3": (F+"CandleStick_Triple", "Three-armed Candlestick", "beauty", (.2, .4, 0, .4), [], {"iron_ore": 1}, 80, (0, 9), 1, "top"),
"candlestand": (F+"CandleStick_Stand", "Lamp Stand", "beauty", (.2, .3, 0, .5), ["healer", "teacher"], {"iron_ore": 1.4}, 60, (0, 9), 1, "side"),
"torch": (F+"Torch_Metal", "Torch", "comfort", (.4, -.3, 0, -.3), ["warden"], {"wood": .6, "iron_ore": .4}, 6, (0, 2), 2, "front"),
"lampbox": (S+"Prop_Light_Small", "Light Tube", "comfort", (0, .5, .4, .2), [], {"circuits": .5}, 12, (4, 9), 2, "side"),
# --- keeping things
"barrel": (F+"Barrel", "Barrel", "food", (0, -.4, .1, .2), ["trader", "fisher"], W(2), 15, (0, 9), 3, "back"),
"barrel_apples": (F+"Barrel_Apples", "Barrel of Apples", "food", (.3, -.2, -.2, 0), ["orchardist"], {"wood": 2, "apple": 4}, 2, (0, 9), 1, "front"),
"keg": (F+"Barrel_Holder", "Keg on a Stand", "company", (.8, -.1, 0, -.5), [], W(3), 18, (0, 9), 1, "side"),
"crate": (F+"Crate_Wooden", "Wooden Crate", "work", (0, -.4, .2, .2), ["trader", "miner"], W(1.5), 8, (0, 9), 4, "back"),
"crate_metal": (F+"Crate_Metal", "Iron-bound Crate", "work", (0, -.2, .5, .4), ["miner", "trader"], {"iron_ore": 2}, 60, (1, 9), 2, "back"),
"apples": (F+"FarmCrate_Apple", "Crate of Fruit", "food", (.3, -.3, -.2, 0), ["orchardist"], {"wood": .6, "apple": 3}, 1, (0, 9), 2, "front"),
"carrots": (F+"FarmCrate_Carrot", "Crate of Carrots", "food", (.1, -.4, 0, 0), ["farmer"], {"wood": .6, "vegetables": 3}, 1, (0, 9), 2, "front"),
"farmcrate": (F+"FarmCrate_Empty", "Farm Crate", "work", (0, -.4, 0, 0), ["farmer", "orchardist"], W(.7), 5, (0, 9), 3, "back"),
"sack": (F+"Bag", "Sack of Grain", "food", (0, -.5, 0, 0), ["farmer"], {"cloth": .3, "wheat": 3}, 1, (0, 9), 3, "back"),
"pouch": (F+"Pouch_Large", "Travel Pouch", "work", (.2, .3, 0, -.6), ["trader"], {"cloth": .6}, 6, (0, 9), 1, "top"),
"chest": (F+"Chest_Wood", "Chest", "comfort", (-.3, 0, .2, .6), ["trader"], {"wood": 3, "iron_ore": .5}, 90, (0, 9), 1, "back"),
"cabinet": (F+"Cabinet", "Cabinet", "comfort", (-.2, 0, .1, .7), [], W(4), 50, (1, 9), 1, "back"),
"nightstand": (F+"Nightstand_Shelf", "Small Shelf", "comfort", (-.2, 0, 0, .4), [], W(2), 30, (0, 9), 1, "side"),
"pegs": (F+"Peg_Rack", "Peg Rack", "work", (0, -.4, .3, .8), [], W(.8), 20, (0, 9), 1, "back"),
"bucket": (F+"Bucket_Wooden_1", "Wooden Bucket", "work", (0, -.4, 0, 0), ["herder", "farmer"], W(.8), 6, (0, 4), 2, "side"),
"bucket2": (F+"Bucket_Metal", "Tin Bucket", "work", (0, -.4, .1, .1), ["herder", "farmer"], {"iron_ore": .7}, 20, (1, 9), 2, "side"),
# --- work
"workbench": (F+"Workbench", "Workbench", "work", (-.2, 0, .5, .1), ["artisan"], {"wood": 4, "iron_ore": .5}, 45, (0, 9), 1, "side"),
"workbench2": (F+"Workbench_Drawers", "Workbench with Drawers", "work", (-.2, .1, .5, .9), ["artisan"], {"wood": 5, "iron_ore": 1}, 50, (1, 9), 1, "side"),
"anvil": (F+"Anvil_Log", "Anvil", "work", (0, -.4, .6, 0), ["artisan", "miner"], {"iron_ore": 4, "wood": 1}, 200, (0, 9), 1, "side"),
"whetstone": (F+"Whetstone", "Whetstone", "work", (0, -.4, .4, .4), ["artisan", "forester"], {"stone": 2}, 40, (0, 9), 1, "side"),
"axe": (F+"Axe_Bronze", "Axe", "work", (0, -.4, .3, 0), ["forester"], {"wood": .5, "iron_ore": .8}, 12, (0, 9), 1, "top"),
"pickaxe": (F+"Pickaxe_Bronze", "Pickaxe", "work", (0, -.4, .3, 0), ["miner"], {"wood": .5, "iron_ore": 1}, 10, (0, 9), 1, "top"),
"ropes": (F+"Rope_1", "Coil of Rope", "work", (0, -.4, .1, .1), ["fisher", "herder"], {"wool": .6}, 5, (0, 9), 2, "side"),
"chain": (F+"Chain_Coil", "Coil of Chain", "work", (0, -.4, .4, 0), ["miner"], {"iron_ore": 1.4}, 50, (1, 9), 1, "side"),
"cauldron": (F+"Cauldron", "Cooking Pot", "food", (.5, -.2, -.4, 0), ["healer", "artisan"], {"iron_ore": 2}, 60, (0, 9), 1, "front"),
"cart": (F+"Stall_Cart_Empty", "Hand Cart", "work", (.5, 0, .2, 0), ["trader"], W(5), 14, (0, 9), 1, "front"),
"stall": (F+"Stall_Empty", "Stall", "company", (.9, .1, 0, 0), ["trader"], {"wood": 5, "cloth": 1}, 16, (0, 9), 1, "front"),
"wagon": (M+"Prop_Wagon", "Wagon", "work", (.3, 0, .3, .1), ["trader", "farmer"], {"wood": 7, "iron_ore": 1}, 25, (0, 3), 1, "side"),
"dummy": (F+"Dummy", "Training Dummy", "work", (.4, -.2, .4, 0), ["warden"], W(2), 7, (0, 9), 1, "back"),
"shield": (F+"Shield_Wooden", "Grandfather's Shield", "meaning", (.2, -.2, .2, .4), ["warden"], W(2), 110, (0, 2), 1, "back"),
"weapons": (F+"WeaponStand", "Rack", "work", (.2, -.3, .5, .6), ["warden", "forester"], W(2.5), 35, (0, 9), 1, "back"),
"cage": (F+"Cage_Small", "Bird Cage", "beauty", (-.2, .2, -.5, 0), ["warden"], {"iron_ore": .8}, 30, (0, 9), 1, "top"),
# --- reading and wondering
"bookstand": (F+"BookStand", "Reading Stand", "meaning", (-.5, .8, .2, .2), ["teacher"], {"wood": 2, "paper": 1}, 45, (1, 9), 1, "side"),
"bookcase": (F+"Bookcase_2", "Bookcase", "meaning", (-.6, .8, .3, .5), ["teacher"], {"wood": 4, "paper": 3}, 60, (1, 9), 2, "back"),
"books": (F+"Book_Stack_1", "Stack of Books", "meaning", (-.6, .9, .2, -.4), ["teacher"], {"paper": 1.5}, 40, (1, 9), 2, "top"),
"books2": (F+"BookGroup_Medium_1", "Row of Books", "meaning", (-.5, .7, .4, .7), ["teacher"], {"paper": 1.5}, 40, (1, 9), 1, "top"),
"scroll": (F+"Scroll_1", "Old Map", "meaning", (-.1, .9, 0, -.2), ["trader"], {"paper": .6}, 80, (0, 9), 1, "top"),
"potion": (F+"Potion_1", "Blue Bottle", "meaning", (-.2, .8, 0, -.3), ["healer"], {"herbs": 1}, 5, (0, 9), 1, "top"),
"bottles": (F+"SmallBottles_1", "Medicine Bottles", "work", (-.2, .4, .2, .3), ["healer"], {"herbs": 1.5}, 6, (0, 9), 2, "top"),
"bottleshelf": (F+"Shelf_Small_Bottles", "Shelf of Remedies", "work", (-.2, .4, .2, .6), ["healer"], {"wood": 1, "herbs": 2}, 25, (0, 9), 1, "back"),
"crystal": (S+"Prop_ItemHolder", "Glowing Curio", "meaning", (0, 1, .2, -.2), [], {"crystal": 1}, 90, (3, 9), 1, "side"),
"cairn": (N+"Rock_Medium_3", "Standing Stone", "meaning", (-.4, .7, -.2, -.1), [], {"stone": 5}, 400, (0, 9), 1, "edge"),
# --- things to look at
"vase": (F+"Vase_2", "Clay Vase", "beauty", (0, .2, -.5, .3), [], {"stone": .8}, 35, (0, 9), 2, "side"),
"vase2": (F+"Vase_4", "Tall Vase", "beauty", (.1, .3, -.5, .4), [], {"stone": 1}, 45, (0, 9), 1, "side"),
"pot": (F+"Pot_1", "Water Pot", "food", (0, -.4, -.2, 0), [], {"stone": .7}, 12, (0, 9), 2, "side"),
"banner": (F+"Banner_1", "Red Banner", "beauty", (.9, .3, 0, 0), [], {"cloth": 1.4, "wood": .5}, 10, (0, 9), 1, "front"),
"banner2": (F+"Banner_2", "Blue Banner", "beauty", (.7, .5, 0, .1), [], {"cloth": 1.4, "wood": .5}, 10, (0, 9), 1, "front"),
"planter": (C+"Prop_Planter_Single", "Stone Planter", "beauty", (.2, 0, -.2, .8), [], {"stone": 2}, 80, (2, 9), 2, "edge"),
"flowers": (N+"Flower_3_Group", "Marigolds", "beauty", (.2, .2, -.8, .2), [], {"herbs": .3}, 1, (0, 9), 4, "edge"),
"flowers2": (N+"Flower_4_Group", "Hill Flowers", "beauty", (-.2, .4, -.8, -.3), [], {"herbs": .3}, 1, (0, 9), 4, "edge"),
"bush": (N+"Bush_Common", "Hedge", "comfort", (-.8, 0, 0, .5), [], {"herbs": .5}, 20, (0, 9), 4, "edge"),
"bush2": (N+"Bush_Common_Flowers", "Flowering Hedge", "beauty", (-.6, .1, -.6, .3), [], {"herbs": .6}, 18, (0, 9), 3, "edge"),
"fern": (N+"Fern_1", "Fern", "beauty", (-.4, .5, -.4, -.5), ["forester"], {"herbs": .3}, 6, (0, 9), 3, "edge"),
"clover": (N+"Clover_1", "Clover Patch", "beauty", (-.1, .4, -.3, -.8), ["herder"], {"herbs": .1}, 3, (0, 9), 3, "edge"),
"greens": (N+"Plant_1", "Kitchen Garden", "food", (-.2, -.5, -.2, .4), ["farmer"], {"vegetables": .5}, 2, (0, 9), 5, "edge"),
"greens2": (N+"Plant_7", "Turmeric Bed", "food", (-.2, -.3, -.3, .3), ["farmer", "healer"], {"herbs": .5}, 2, (0, 9), 4, "edge"),
"mushrooms": (N+"Mushroom_Common", "Mushroom Log", "food", (-.5, .5, 0, -.6), ["forester"], {"wood": .5, "mushroom": 1}, 2, (0, 9), 3, "edge"),
"path": (N+"RockPath_Round_Wide", "Stepping Stones", "beauty", (.1, 0, 0, .7), [], {"stone": 1.5}, 100, (0, 9), 2, "front"),
"fence": (M+"Prop_WoodenFence_Single", "Wooden Fence", "comfort", (-.9, -.2, .2, .8), ["herder"], W(1.2), 12, (0, 9), 4, "edge"),
"railing": (M+"Prop_MetalFence_Simple", "Iron Fence", "comfort", (-.8, 0, .4, .9), [], {"iron_ore": 1.4}, 70, (1, 9), 4, "edge"),
"railing2": (M+"Prop_MetalFence_Ornament", "Ornate Fence", "beauty", (-.4, .2, .1, .9), [], {"iron_ore": 2}, 80, (1, 9), 3, "edge"),
# --- the later ages
"ac": (C+"Prop_ACUnit", "Cooler", "comfort", (-.1, -.2, .4, .2), [], {"machines": .6}, 14, (3, 9), 1, "back"),
"computer": (S+"Prop_Computer", "Computer Desk", "meaning", (-.5, .6, .8, .1), ["teacher", "trader", "artisan"], {"circuits": 1}, 9, (4, 9), 1, "side"),
"fan": (S+"Prop_Fan_Small", "Fan", "comfort", (0, -.2, .2, 0), [], {"machines": .4}, 12, (3, 9), 1, "side"),
"tank": (S+"Prop_Barrel_Large", "Water Tank", "comfort", (0, -.4, .3, .4), ["farmer"], {"machines": .4, "iron_ore": 1}, 25, (2, 9), 1, "back"),
"locker": (S+"Prop_Chest", "Metal Locker", "comfort", (-.3, 0, .6, .6), ["miner"], {"iron_ore": 2}, 60, (3, 9), 1, "back"),
"cratex": (S+"Prop_Crate3", "Shipping Crate", "work", (0, -.2, .4, .2), ["trader"], {"machines": .2}, 30, (3, 9), 2, "back"),
"terminal": (S+"Prop_AccessPoint", "Home Terminal", "company", (.3, .6, .5, .1), [], {"circuits": 1.2}, 10, (5, 9), 1, "side"),
# --- planted when a child is born, and grown up alongside them
"tree_mango": (N+"CommonTree_1", "Mango Tree", "meaning", (0, 0, -.6, .2), ["orchardist"], {"mango": .5}, 130, (0, 9), 1, "tree"),
"tree_haldu": (N+"CommonTree_3", "Haldu Tree", "meaning", (0, .3, -.4, 0), ["forester", "warden"], {"wood": .2}, 220, (0, 9), 1, "tree"),
"tree_deodar": (N+"Pine_2", "Deodar", "meaning", (-.3, .2, -.2, .2), [], {"wood": .2}, 260, (0, 9), 1, "tree"),
}


SHOWN = {"fern": .13, "bush": .55, "bush2": .55, "tree_haldu": .8, "tree_mango": .8, "tree_deodar": .8, "cairn": .42, "wagon": .85, "flowers": .8, "flowers2": .8, "greens": .8, "greens2": .8, "path": .7}


def bounds(path):
    g = json.load(open(path, encoding="utf8")); lo, hi = np.full(3, 1e9), np.full(3, -1e9)
    def mat(n):
        if "matrix" in n: return np.array(n["matrix"], float).reshape(4, 4).T
        m = np.eye(4); x, y, z, w = n.get("rotation", (0, 0, 0, 1))
        m[:3, :3] = np.array([[1-2*(y*y+z*z), 2*(x*y-z*w), 2*(x*z+y*w)], [2*(x*y+z*w), 1-2*(x*x+z*z), 2*(y*z-x*w)], [2*(x*z-y*w), 2*(y*z+x*w), 1-2*(x*x+y*y)]]) * np.array(n.get("scale", (1, 1, 1)))
        m[:3, 3] = n.get("translation", (0, 0, 0)); return m
    def walk(i, m):
        nonlocal lo, hi
        n = g["nodes"][i]; m = m @ mat(n)
        if "mesh" in n:
            for p in g["meshes"][n["mesh"]]["primitives"]:
                a = g["accessors"][p["attributes"]["POSITION"]]
                for c in np.array(np.meshgrid(*zip(a["min"], a["max"]))).T.reshape(-1, 3):
                    q = (m @ np.append(c, 1))[:3]; lo = np.minimum(lo, q); hi = np.maximum(hi, q)
        for c in n.get("children", []): walk(c, m)
    for r in g["scenes"][g.get("scene", 0)]["nodes"]: walk(r, np.eye(4))
    return lo, hi


out = {"_doc": "Written by tools/make_assets.py. Everything people can own. size = metres (x, y, z), low = where its underside is, like = pull on (outgoing, imaginative, head, orderly), made = materials, years = how long it lasts, ages = first and last age."}
goods = json.load(open(os.path.join(P, "data/goods.json"), encoding="utf8")); jobs = json.load(open(os.path.join(P, "data/people.json"), encoding="utf8"))["jobs"]
for k, (f, name, need, like, js, made, years, ages, most, spot) in A.items():
    assert all(g in goods for g in made), k; assert all(j in jobs for j in js), k
    z = SHOWN.get(k, 1.0); lo, hi = bounds(os.path.join(P, f + ".gltf")); lo, hi = lo * z, hi * z; s = hi - lo
    out[k] = dict(name=name, path=f + ".gltf", need=need, like=list(like), jobs=js, made=made, years=years, ages=list(ages), most=most, spot=spot, scale=z,
                  size=[round(float(v), 2) for v in s], low=round(float(lo[1]), 2), mid=[round(float((lo[0] + hi[0]) / 2), 2), round(float((lo[2] + hi[2]) / 2), 2)])
json.dump(out, open(os.path.join(P, "data/assets.json"), "w", encoding="utf8"), ensure_ascii=False, separators=(",", ":"))
print(len(A), "assets;", "largest", sorted(((max(v["size"]), k) for k, v in out.items() if k[0] != "_"), reverse=True)[:8], "flat/odd", [(k, v["size"], v["low"]) for k, v in out.items() if k[0] != "_" and (v["low"] < -.15 or min(v["size"]) < .05)])
