"""Spelling slips in the map data's names (run last: after build_roads.py, build_signs.py): twin places.json, signs.json"""
import json, re
from common import OUT
WRONG = {"Holy Angels' Convent Schoolk": "Holy Angels' Convent School", "District Sports Stadium Haldium": "District Sports Stadium Haldwani", "jay golu dev tempel": "Jai Golu Dev Temple", "kannu ki dukaan": "Kannu Ki Dukaan", "Panchshell Colony": "Panchsheel Colony", "Shree ShaniDev Automobile": "Shree Shani Dev Automobile"}
fix = lambda n: re.sub(" {2,}", " ", WRONG.get(n.strip(), n.strip())); count = 0
def walk(v):
    global count
    if isinstance(v, str): w = fix(v); count += w != v; return w
    return [walk(i) for i in v] if isinstance(v, list) else {k: walk(i) for k, i in v.items()} if isinstance(v, dict) else v
for f in ("places.json", "signs.json"):
    d = walk(json.load(open(OUT + "/" + f, encoding="utf8"))); json.dump(d, open(OUT + "/" + f, "w", encoding="utf8"), ensure_ascii=False, separators=(",", ":"))
print(count, "names corrected")
