"""Which files the Windows game needs -> preset "Windows" in export_presets.cfg. Godot follows scenes, not what scripts load by path:
this reads the scripts of the real-size map and every script they use, and lists the files they name, with all creature models.
Run after adding files:  python tools/twin/pack_list.py"""
import glob, json, os, re
os.chdir(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
keep, seen, todo = {"scenes/twin.tscn", "scenes/player.tscn"}, set(), [p.replace("\\", "/") for p in glob.glob("scripts/twin/*.gd")]
while todo:
    s = todo.pop()
    if s in seen: continue
    seen.add(s)
    for f in re.findall(r'"res://([^"%]+\.[a-z0-9]+)"', open(s, encoding="utf8").read()):
        if f.endswith(".gd"): todo.append(f)
        elif not f.endswith((".json", ".bin")): keep.add(f)
keep |= {r["model"] for k, r in json.load(open("data/creatures.json", encoding="utf8")).items() if k != "_doc"}
for g in ("shaders/twin/*.gdshader", "data/twin/*.png", "assets/sounds/*.wav"): keep |= {p.replace("\\", "/") for p in glob.glob(g)}
keep.discard("scenes/arena.tscn")
gone = [f for f in keep if not os.path.exists(f)]
assert not gone, gone
t = open("export_presets.cfg", encoding="utf8").read()
a = t.index('name="Windows"'); b = t.index("[preset.1.options]")
p = re.sub(r'export_filter=.*', 'export_filter="resources"', t[a:b])
p = re.sub(r'export_files=.*', lambda m: "export_files=PackedStringArray(%s)" % ", ".join('"res://%s"' % f for f in sorted(keep)), p)
p = re.sub(r'include_filter=.*', 'include_filter="scripts/*.gd, data/*.json, data/twin/*.bin, shaders/twin/*.gdshaderinc"', p)
open("export_presets.cfg", "w", encoding="utf8", newline="\n").write(t[:a] + p + t[b:])
print(len(seen), "scripts,", len(keep), "files,", round(sum(os.path.getsize(f) for f in keep) / 1e6, 1), "MB before what they need themselves")
