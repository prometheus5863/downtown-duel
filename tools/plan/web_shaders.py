"""Which shaders the browser version really uses -> export/site/app/shaders.json.gz. site/start.js prepares them while the files are still coming.
Opens the finished page in the installed Edge (no window), once as a computer and once as a phone, goes through all four events, walks and looks from above.
   python tools/plan/web_shaders.py [address, default http://localhost:8061/app/index.html]
Run it after every export: the texts must be letter for letter those that Godot sends (whatever differs is simply prepared later, while it is needed)."""
import gzip, json, os, sys, time
from concurrent.futures import ThreadPoolExecutor
from playwright.sync_api import sync_playwright
P = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
OUT = os.path.join(P, "export", "site", "app", "shaders.json.gz")
EVENTS = ["ramlila", "bazaar", "stadium", "gaula"]


def visit(address, event, size, phone):
    with sync_playwright() as p:
        b = p.chromium.launch(channel="msedge", headless=True, args=["--use-angle=d3d11", "--ignore-gpu-blocklist", "--enable-gpu", "--mute-audio"])
        g = b.new_context(viewport=size, is_mobile=phone, has_touch=phone, device_scale_factor=3 if phone else 1).new_page()
        said = []; g.on("console", lambda m: said.append(m.text[:200]) if m.type == "error" else None); g.on("requestfailed", lambda r: said.append("not loaded: " + r.url))
        for go in range(3):                                                                      # a computer with much to do may run out of connections for a moment
            g.goto(f"{address}?{event}&record", wait_until="commit"); t = time.time()
            while not (there := g.evaluate("() => typeof planner !== 'undefined' && !!planner.ready")) and time.time() - t < 90: g.wait_for_timeout(300)
            if there: break
            print(f"{event}: the town didn't stand, once more.", g.evaluate("() => (document.getElementById('state') || {}).textContent"), said[-4:], flush=True)
        assert there, f"{event}: the town never stood"
        first = time.time() - t
        g.keyboard.press("Escape")
        for k in ["v", None, "v", "t", None, "t", "f", None]:                                  # on foot and back, from above and back, the whole event
            if k: g.keyboard.press(k)
            g.wait_for_timeout(900)
        r = g.evaluate("() => ({ used: planner.used, attributes: planner.attributes, stats: planner.stats })"); b.close()
        return event + (" on a phone" if phone else ""), first, r, "p" if phone else "c"


def fold(texts):
    """the lines of all texts once, and each text as a list of [first line, how many]"""
    pool, where, out = [], {}, []
    def put(l):
        where.setdefault(l, []).append(len(pool)); pool.append(l)
    for t in texts:
        lines, i, pieces, fresh = t.split("\n"), 0, [], None
        while i < len(lines):
            best = (0, 0)
            for j in where.get(lines[i], [])[:200]:
                n = 0
                while i + n < len(lines) and j + n < len(pool) and pool[j + n] == lines[i + n] and (fresh is None or j + n < fresh): n += 1
                best = max(best, (n, -j))
            if best[0] >= 4 or (best[0] and i + best[0] == len(lines)):
                fresh = None; pieces.append([-best[1], best[0]]); i += best[0]
            else:
                if fresh is None: fresh = len(pool); pieces.append([fresh, 0])
                put(lines[i]); pieces[-1][1] += 1; i += 1
        assert "\n".join("\n".join(pool[a:a + n]) for a, n in pieces) == t
        out.append(pieces)
    return pool, out


def main():
    address = sys.argv[1] if len(sys.argv) > 1 else "http://localhost:8061/app/index.html"
    if os.path.exists(OUT): os.replace(OUT, OUT + ".old")                                       # else the page would hand out what it knows already, which is fine, but hides what it doesn't
    jobs = [(address, e, {"width": 1500, "height": 900}, False) for e in EVENTS] + [(address, e, {"width": 390, "height": 780}, True) for e in EVENTS]
    try:
        with ThreadPoolExecutor(3) as pool: got = list(pool.map(lambda a: visit(*a), jobs))
    except BaseException:
        if os.path.exists(OUT + ".old"): os.replace(OUT + ".old", OUT)
        raise
    seen, book = {}, []                                                                         # who: "c" computers, "p" phones, "cp" both
    for event, first, r, who in got:
        new = 0
        for s in r["used"]:
            k = s["v"], s["f"]
            if k not in seen: seen[k] = s; s["who"] = ""; book.append(s); new += 1
            if who not in seen[k]["who"]: seen[k]["who"] += who
        print(f"{event}: the town stood after {first:.0f} s, {len(r['used'])} shaders, {new} of them new, {r['stats']['skipped']} left out")
    pool, pieces = fold([x for s in book for x in (s["v"], s["f"])])
    d = {"attributes": got[0][2]["attributes"], "lines": pool, "shaders": [{"b": s["b"], "t": s["t"], "who": s["who"], "v": pieces[2 * i], "f": pieces[2 * i + 1]} for i, s in enumerate(book)]}
    raw = json.dumps(d, separators=(",", ":")).encode()
    with open(OUT, "wb") as f: f.write(gzip.compress(raw, 9, mtime=0))
    if os.path.exists(OUT + ".old"): os.remove(OUT + ".old")
    print(f"{len(book)} shaders ({sum('c' in s['who'] for s in book)} for a computer, {sum('p' in s['who'] for s in book)} for a phone), {sum(len(s['v']) + len(s['f']) for s in book) / 1e6:.1f} MB of text in {os.path.getsize(OUT) / 1e3:.0f} KB")


main()
