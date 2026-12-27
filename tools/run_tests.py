"""Runs every tests/test_*.gd and summarises PASS / FAIL.
   Run: python tools/run_tests.py [project_dir] [parts of names ...] [--no-window]       (". plan crowd examples report" = the crowd planner)
   Tests with "## windowed" at the top need a real graphics card: they run in windows on a desktop of their own (quiet.py), three at a time.
   "## parts: a b | c d" splits a test into processes of its own that get those words as arguments.
   Godot is taken from $GODOT, else C:/Godot/Godot_v4.7.2-stable_win64_console.exe, else `godot` on PATH."""
import glob, os, re, subprocess, sys, time
from concurrent.futures import ThreadPoolExecutor
ARGS = [a for a in sys.argv[1:] if not a.startswith("--")]
P = ARGS[0] if ARGS else "."
NAMES = ARGS[1:] or [""]
GODOT = os.environ.get("GODOT") or next(
    (g for g in ["C:/Godot/Godot_v4.7.2-stable_win64_console.exe"] if os.path.exists(g)), "godot")


def jobs(t):
    """[(file, windowed, part)]"""
    top = open(t, encoding="utf-8").read(2000)
    windowed = "## windowed" in top
    parts = re.search(r"^## parts: (.+)$", top, re.M)
    return [(t, windowed, p.split()) for p in parts.group(1).split("|")] if parts else [(t, windowed, [])]


def run(job):
    t, windowed, part = job
    name = os.path.basename(t)
    began = time.time()
    quiet = [sys.executable, os.path.join(os.path.dirname(os.path.abspath(__file__)), "quiet.py")]
    p = subprocess.Popen((quiet if windowed else []) + [GODOT] + (["--resolution", "1600x900"] if windowed else ["--headless"])
                         + ["--path", P, "-s", "res://tests/" + name] + (["--"] + part if part else []),
                         stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, encoding="utf-8", errors="replace")
    try:
        out, code = p.communicate(timeout=400)[0], p.returncode
    except subprocess.TimeoutExpired:
        if os.name == "nt":                                    # with everything it started
            subprocess.run(["taskkill", "/F", "/T", "/PID", str(p.pid)], capture_output=True)
        p.kill()
        out, code = p.communicate()[0] + "\nTIMEOUT", 1
    return name + (" (%s)" % " ".join(part) if part else ""), out, code, time.time() - began


bad = 0
todo = [j for t in sorted(glob.glob(os.path.join(P, "tests", "test_*.gd"))) if any(n in os.path.basename(t) for n in NAMES) for j in jobs(t)]
if "--no-window" in sys.argv:
    print("left out, they need a window:", ", ".join(sorted({os.path.basename(j[0]) for j in todo if j[1]})) or "none")
    todo = [j for j in todo if not j[1]]
# each test is its own process with its own save file, so a few can run side by side
with ThreadPoolExecutor(min(4, max(1, (os.cpu_count() or 4) // 2))) as pool, ThreadPoolExecutor(3) as screen:
    for f in [(screen if j[1] else pool).submit(run, j) for j in todo]:
        name, out, code, took = f.result()
        lines = out.splitlines()
        fails = [l for l in lines if l.startswith("FAIL ")]
        errors = [l for l in lines if l.startswith(("SCRIPT ERROR", "ERROR:"))]
        passes = sum(l.startswith("PASS") for l in lines)
        ok = code == 0 and not fails and not errors and passes > 0
        print(f"{'ok  ' if ok else 'FAIL'} {name}: {passes} passed, {len(fails)} failed, {len(errors)} engine errors, {took:.0f} s", flush=True)
        for l in fails + errors[:10]:
            print("     ", l)
        if not ok and not fails and not errors:
            print("\n".join("      " + l for l in lines[-15:]))
        bad += not ok
print("ALL TESTS PASSED" if not bad else f"{bad} TEST FILE(S) FAILED")
sys.exit(1 if bad else 0)
