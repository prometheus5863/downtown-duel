"""A whole Windows release in one go (one to two minutes): lists the files the program needs, exports it, looks into the finished pack from an empty
   folder, starts the real program and closes its window (exit code must be 0), and zips it.
     python tools/build_windows.py planner       Haldwani Crowd Planner -> export/haldwani-crowd-planner-windows.zip
     python tools/build_windows.py               the game on the real-size map -> export/haldwani-windows.zip
   --no-zip leaves the zip out. The planner also plays a short evening from the first arrival to the report by itself.
   Godot is taken from $GODOT, else C:/Godot/Godot_v4.7.2-stable_win64_console.exe, else `godot` on PATH (export templates installed)."""
import ctypes, json, os, re, subprocess, sys, tempfile, time, zipfile
from concurrent.futures import ThreadPoolExecutor
P = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
if os.name == "nt" and not os.environ.get("QUIET"):                                         # on a desktop of its own: the windows it opens don't disturb anybody
    import quiet; os.environ["QUIET"] = "1"; sys.exit(quiet.run([sys.executable, *sys.argv]))
PLANNER = "planner" in sys.argv
OUT, NAME, PRESET, README = (("haldwani-crowd-planner", "Haldwani Crowd Planner", "Planner", "README_PLANNER.txt") if PLANNER
                             else ("haldwani-windows", "Haldwani", "Windows", "README_WINDOWS.txt"))
ZIP = os.path.join(P, "export", "haldwani-crowd-planner-windows.zip" if PLANNER else "haldwani-windows.zip")
OUT = os.path.join(P, "export", OUT)
EXE, PCK = os.path.join(OUT, NAME + ".exe"), os.path.join(OUT, NAME + ".pck")
GODOT = os.environ.get("GODOT") or next((g for g in ["C:/Godot/Godot_v4.7.2-stable_win64_console.exe"] if os.path.exists(g)), "godot")


def run(a, cwd=P, limit=400, **env):
    r = subprocess.run(a, cwd=cwd, capture_output=True, text=True, encoding="utf-8", errors="replace", timeout=limit, env={**os.environ, **env})
    return r.returncode, r.stdout + r.stderr


def need(ok, what, log=""):
    print(("ok    " if ok else "FAIL  ") + what, flush=True)
    if not ok:
        print("\n".join("      " + l for l in log.splitlines()[-20:])); sys.exit(1)


def close(pid):
    """what clicking the X does"""
    u = ctypes.windll.user32; n = [0]
    @ctypes.WINFUNCTYPE(ctypes.c_bool, ctypes.c_void_p, ctypes.c_void_p)
    def each(h, _):
        q = ctypes.c_ulong(); u.GetWindowThreadProcessId(ctypes.c_void_p(h), ctypes.byref(q))
        if q.value == pid and u.IsWindowVisible(ctypes.c_void_p(h)):
            u.PostMessageW(ctypes.c_void_p(h), 0x0010, None, None); n[0] += 1
        return True
    u.EnumWindows(each, None); return n[0]


def try_it(args, seconds, **env):
    """starts the finished program, waits, closes its window"""
    p = subprocess.Popen([EXE, *args], env={**os.environ, **env}); time.sleep(seconds)
    alive = p.poll() is None; hit = close(p.pid)
    try: c = p.wait(20)
    except subprocess.TimeoutExpired: p.kill(); p.wait(); c = "none, it had to be stopped"
    need(alive and hit > 0 and c == 0, f"the real program: ran {alive}, window closed, exit code {c}")


def leave(mode):
    try: return mode, *run([GODOT, "--path", ".", "-s", "tools/twin/quit_check.gd"], limit=60, MODE=mode)
    except subprocess.TimeoutExpired as e: return mode, -1, "it never ended"


c, o = run([sys.executable, os.path.join(P, "tools", "twin", "pack_list.py")])
need(c == 0, "files: " + next((l for l in o.splitlines() if l.startswith(PRESET)), ""), o)
c, o = run([GODOT, "--headless", "--path", ".", "--import"]); need(c == 0, "import", o)
if not PLANNER:
    with ThreadPoolExecutor(2) as pool:
        for m, c, o in pool.map(leave, ["menu", "start", "loading", "moving"]): need(c == 0 and "SCRIPT ERROR" not in o, f"leaving the game ({m}): exit code {c}", o)
os.makedirs(OUT, exist_ok=True)
c, o = run([GODOT, "--headless", "--path", ".", "--export-release", PRESET, EXE])
need(c == 0 and "ERROR" not in o and os.path.getsize(PCK) > (40 if PLANNER else 60) * 2**20, f"export: exe {os.path.getsize(EXE) / 1e6:.0f} MB, pack {os.path.getsize(PCK) / 1e6:.0f} MB", o)
with tempfile.TemporaryDirectory(ignore_cleanup_errors=True) as d:                          # away from the project, so that nothing is found there by chance
    c, o = run([GODOT, "--headless", "--main-pack", PCK, "-s", os.path.join(P, "tools", "check_pack.gd")], cwd=d)
    need("PACK OK" in o, "pack: " + " ".join(re.findall(r"^pack: (.*)$", o, re.M)), o)
    if PLANNER:                                                                             # its settings and plans stay in this folder too
        c, o = run([EXE, "--", "check=" + d.replace("\\", "/")], cwd=d, limit=120, APPDATA=d)
        r = json.load(open(os.path.join(d, "check.json"), encoding="utf8")) if os.path.exists(os.path.join(d, "check.json")) else {}
        need(c == 0 and r.get("ok") and "ERROR" not in o, f"the real program: {r.get('came')} people came, all out {r.get('empty')} s after the alarm, report written, exit code {c}", o + "\n" + json.dumps(r))
        try_it([], 8, APPDATA=d)
if not PLANNER: try_it(["--resolution", "1280x720", "--", "windowed", "check"], 14)
if "--no-zip" not in sys.argv:
    with zipfile.ZipFile(ZIP, "w", zipfile.ZIP_DEFLATED, compresslevel=6) as z:
        z.write(EXE, NAME + ".exe"); z.write(PCK, NAME + ".pck"); z.write(os.path.join(P, "docs", README), "README.txt")
    need(True, f"zip: {ZIP}  {os.path.getsize(ZIP) / 1e6:.0f} MB")
