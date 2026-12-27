"""Which files the programs need -> presets "Windows" (the game), "Planner" (Haldwani Crowd Planner) and "Planner Web" (its browser version) in export_presets.cfg.
Godot follows scenes, not what scripts load by path: this reads the scripts of each program and every script they use, and lists the files they name.
Run after adding files:  python tools/twin/pack_list.py"""
import glob, json, os, re
os.chdir(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
find = lambda *g: {p.replace("\\", "/") for q in g for p in glob.glob(q)}


def follow(start):
    """every script used, and every other file they name"""
    keep, seen, todo = set(), set(), list(start)
    while todo:
        s = todo.pop()
        if s in seen: continue
        seen.add(s)
        for f in re.findall(r'"res://([^"%]+\.[a-z0-9]+)"', open(s, encoding="utf8").read()):
            if f.endswith(".gd"): todo.append(f)
            else: keep.add(f)
    return seen, keep


def write(preset, seen, keep, include):
    """data that Godot doesn't import (json, bin, txt ...) goes in by name pattern, everything else file by file"""
    keep = {f for f in keep if not f.endswith((".json", ".bin", ".txt", ".html", ".gdshaderinc", ".town"))}
    gone = [f for f in keep if not os.path.exists(f)]
    assert not [f for f in gone if not f.startswith("data/web/")], gone         # those of the browser version are made by tools/build_site.py
    t = open("export_presets.cfg", encoding="utf8").read()
    a = t.index('name="%s"' % preset); b = t.index(".options]", a)
    p = re.sub(r'export_filter=.*', 'export_filter="resources"', t[a:b])
    p = re.sub(r'export_files=.*', lambda m: "export_files=PackedStringArray(%s)" % ", ".join('"res://%s"' % f for f in sorted(keep)), p)
    p = re.sub(r'include_filter=.*', 'include_filter="%s"' % include, p)
    open("export_presets.cfg", "w", encoding="utf8", newline="\n").write(t[:a] + p + t[b:])
    print("%s: %d scripts, %d files, %.1f MB before what they need themselves" % (preset, len(seen), len(keep), sum(os.path.getsize(f) for f in keep if f not in gone) / 1e6))


seen, keep = follow(find("scripts/twin/*.gd"))
keep |= {"scenes/twin.tscn", "scenes/player.tscn"} | {r["model"] for k, r in json.load(open("data/creatures.json", encoding="utf8")).items() if k != "_doc"}
keep |= find("shaders/twin/*.gdshader", "data/twin/*.png", "assets/sounds/*.wav")
keep.discard("scenes/arena.tscn")
write("Windows", seen, keep, "scripts/*.gd, data/*.json, data/twin/*.bin, shaders/twin/*.gdshaderinc, shaders/plan/*.gdshaderinc")

browser = {"scripts/plan/" + f for f in ("show.gd", "show_ui.gd", "crowd_gl.gd", "replay.gd", "fetch.gd")}
seen, keep = follow((find("scripts/plan/*.gd") - browser) | {"scripts/twin/world.gd", "scripts/twin/light.gd"})
keep |= seen | {"scenes/planner.tscn", "data/twin/sat.png", "data/twin/far_sat.png"} | find("shaders/twin/*.gdshader", "shaders/plan/*.gdshader")
write("Planner", seen, keep, "data/plans/*.json, data/twin/*.json, data/twin/*.bin, data/report/*, shaders/plan/*.txt, shaders/plan/*.gdshaderinc, shaders/twin/*.gdshaderinc")

# The browser version loads everything over the net, so what only the calculation, the report and people sitting in cars need stays away.
seen, keep = follow({"scripts/plan/show.gd", "scripts/twin/world.gd", "scripts/twin/light.gd"})
keep -= {"assets/plan/figures.res", "assets/characters/T_Hair_1_BaseColor.png", "shaders/twin/people.gdshader", "shaders/twin/sky.gdshader", "shaders/twin/pool.gdshader", "shaders/twin/glow.gdshader"}
keep = {f for f in keep if not f.endswith((".glb", ".gltf"))} | seen | {"scenes/show.tscn"} | {"shaders/twin/%s.gdshader" % f for f in ("terrain", "facade", "road", "roof")}
write("Planner Web", seen, keep, "shaders/plan/*.gdshaderinc, shaders/twin/*.gdshaderinc")          # the map comes beside it (tools/build_site.py)
