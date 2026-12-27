"""The web page of the crowd planner, all of it, in export/site (git-ignored). tools/publish_site.py puts it online.
     python tools/build_site.py                 exports the 3D town again, builds the page and does whatever else is missing
     python tools/build_site.py page check      only these steps:
   town     the map for the browser                          tools/plan/pack_town.py            1 min
   figures  the people for the browser                       tools/plan/pack_figures.gd         10 s
   runs     the four examples, worked out and recorded       tools/plan/record.gd, pack_runs.py 5 min, graphics card
   app      the browser version of the planner               site/app.html, start.js, town.js   20 s, Godot's export templates
   shaders  what the graphics card has to prepare            tools/plan/web_shaders.py          1 min, Edge and Playwright
   film     the film and the pictures                        tools/plan/film.py                 4 min, graphics card, ffmpeg
   page     index.html, reports, README                      site/
   check    are all files there, is nothing private in them"""
import functools, glob, gzip, http.server, json, os, re, shutil, subprocess, sys, threading
from concurrent.futures import ThreadPoolExecutor
P = os.path.abspath(os.path.join(os.path.dirname(__file__), "..")); os.chdir(P)
GODOT = os.environ.get("GODOT") or next((g for g in ["C:/Godot/Godot_v4.7.2-stable_win64_console.exe"] if os.path.exists(g)), "godot")
SITE, APP = "export/site", "export/site/app"
ALARM = {"ramlila-evening": 20.0, "stadium-final": 17.0, "bazaar-diwali": 19.0, "gaula-flood": 5.3333}     # the hour of the evacuation test
here = os.path.exists


def call(*a, limit=900, quiet=False):
    r = subprocess.run([str(x) for x in ([sys.executable, "tools/quiet.py"] if quiet else []) + list(a)], capture_output=True, text=True, encoding="utf-8", errors="replace", timeout=limit)
    bad = [l for l in (r.stdout + r.stderr).splitlines() if "SCRIPT ERROR" in l or l.startswith("ERROR") and "leaked" not in l and "in use at exit" not in l]
    if r.returncode or bad: sys.exit("FAIL  %s\n%s" % (" ".join(map(str, a))[:120], "\n".join((bad or (r.stdout + r.stderr).splitlines())[-15:])))
    return r.stdout


def town(): print(call(sys.executable, "tools/plan/pack_town.py", APP).strip().splitlines()[-1])
def figures(): call(GODOT, "--headless", "--path", ".", "-s", "tools/plan/pack_figures.gd"); print("figures: %.1f MB" % (os.path.getsize("data/web/figures.res") / 1e6))


def runs():
    for e, h in ALARM.items():
        out = f"export/runs/{e}"
        if os.path.isdir(out): shutil.rmtree(out)
        call(GODOT, "--path", ".", "-s", "tools/plan/record.gd", "--", f"plan=res://data/plans/{e}.json", f"alarm={h}", f"out={P}/{out}".replace("\\", "/"), "report", quiet=True); print("recorded:", e, flush=True)
    print(call(sys.executable, "tools/plan/pack_runs.py").strip().splitlines()[-1])


def app():
    call(sys.executable, "tools/twin/pack_list.py"); call(GODOT, "--headless", "--path", ".", "--export-release", "Planner Web", APP + "/index.html")
    def one(n):
        b = open(f"{APP}/{n}", "rb").read(); z = gzip.compress(b, 9, mtime=0); open(f"{APP}/{n}.gz", "wb").write(z); return n, len(b), len(z)
    with ThreadPoolExecutor(2) as pool: got = list(pool.map(one, ["index.wasm", "index.pck"]))
    sizes = {n.split(".")[1]: b for n, a, b in got} | {"town": os.path.getsize("data/web/centre.town")}
    h = open(APP + "/index.html", encoding="utf8").read(); h = re.sub(r"/\*sizes\*/.*?/\*sizes\*/", lambda m: "/*sizes*/" + json.dumps(sizes) + "/*sizes*/", h)
    open(APP + "/index.html", "w", encoding="utf8", newline="\n").write(h)
    for f in ["site/start.js", "site/town.js", "data/web/centre.town"]: shutil.copy(f, APP)
    print("app: " + ", ".join("%s %.1f -> %.1f MB" % (n, a / 1e6, b / 1e6) for n, a, b in got))


class Quiet(http.server.SimpleHTTPRequestHandler):
    def log_message(self, *a): pass


def shaders():
    s = http.server.ThreadingHTTPServer(("127.0.0.1", 0), functools.partial(Quiet, directory=SITE)); threading.Thread(target=s.serve_forever, daemon=True).start()
    print(call(sys.executable, "tools/plan/web_shaders.py", f"http://127.0.0.1:{s.server_port}/app/index.html").strip().splitlines()[-1]); s.shutdown()


def film(): print(call(sys.executable, "tools/plan/film.py"))


def page():
    from PIL import Image
    os.makedirs(SITE + "/media", exist_ok=True)
    for f in ["index.html", "README.md"]: shutil.copy("site/" + f, SITE)
    open(SITE + "/.nojekyll", "w").close()                                    # GitHub takes the files as they are
    for f in ["plan", "report"]: Image.open(f"docs/planner/{f}.jpg").convert("RGB").resize((1200, 675), Image.LANCZOS).save(f"{SITE}/media/{f}.jpg", quality=84, optimize=True, progressive=True)
    for e in ALARM:
        r = sorted(glob.glob(f"export/runs/{e}/reports/*/report.html"))[-1]; h = open(r, encoding="utf8").read(); os.makedirs(f"{SITE}/report/{e}", exist_ok=True)
        back = '<p class="screen" style="font:15px/1.5 system-ui,sans-serif;margin:14px auto 0;max-width:62rem;padding:0 1rem"><a href="../../">Haldwani Crowd Planner</a> · <a href="../../app/?%s">this event in 3D</a></p><style>@media print{.screen{display:none}}</style>' % e
        assert h.count("<body") == 1; h = re.sub(r"(<body[^>]*>)", lambda m: m.group(1) + back, h, count=1); open(f"{SITE}/report/{e}/report.html", "w", encoding="utf8", newline="\n").write(h)
    print("page: %d reports" % len(ALARM))


RAW = {"index.wasm", "index.pck", "index.png"}                               # only the packed ones are fetched
def files(): return [f.replace("\\", "/") for f in glob.glob(SITE + "/**", recursive=True, include_hidden=True) if os.path.isfile(f) and not (os.path.dirname(f).endswith("app") and os.path.basename(f) in RAW)]


def check():
    all_ = files(); big = max(all_, key=os.path.getsize); total = sum(map(os.path.getsize, all_)) / 1e6; bad = []
    if os.path.getsize(big) > 95e6: bad.append(big + " is too big for GitHub")
    for f in [f for f in all_ if f.endswith("index.html")]:
        for u in re.findall(r'(?:href|src|poster)="([^"#?]+)', open(f, encoding="utf8").read()):
            if not re.match(r"[a-z]+:|\$", u) and not here(os.path.join(os.path.dirname(f), u)): bad.append(f"{f}: {u} is missing")
    for f in ["app/shaders.json.gz", "app/all.town", "app/cover.jpg", "app/centre.town"] + [f"app/runs/{e}.run" for e in ALARM]:
        if not here(f"{SITE}/{f}"): bad.append(f + " is missing")
    who = {w.lower().encode() for w in [os.path.basename(os.path.expanduser("~")), os.environ.get("USERNAME", ""), subprocess.run(["git", "config", "user.email"], capture_output=True, text=True).stdout.strip(), "users/", "users\\"] if len(w) > 4}
    for f in [f for f in all_ if f.endswith((".html", ".js", ".md", ".json", ".gz", ".run"))]:
        b = open(f, "rb").read(); b = (gzip.decompress(b) if f.endswith(".gz") else b).lower()
        for w in who:
            if w in b and not (w == b"users/" and f.endswith("index.wasm.gz")): bad.append(f"{f} says {w.decode()}")
    print("check: %d files, %.0f MB, the biggest %s with %.1f MB" % (len(all_), total, big, os.path.getsize(big) / 1e6))
    if bad: sys.exit("FAIL  " + "\n      ".join(bad))


if __name__ == "__main__":
    os.makedirs(APP + "/runs", exist_ok=True); os.makedirs("data/web", exist_ok=True)
    want = sys.argv[1:] or ([] if here("data/web/centre.town") and here(APP + "/all.town") else ["town"]) + ([] if here("data/web/figures.res") else ["figures"]) + ([] if all(here(f"{APP}/runs/{e}.run") for e in ALARM) else ["runs"]) \
        + ["app", "shaders"] + ([] if here(SITE + "/media/film.mp4") else ["film"]) + ["page", "check"]
    for w in want: print("--", w, flush=True); {"town": town, "figures": figures, "runs": runs, "app": app, "shaders": shaders, "film": film, "page": page, "check": check}[w]()
