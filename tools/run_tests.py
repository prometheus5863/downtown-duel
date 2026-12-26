"""Runs every tests/test_*.gd headless and summarises PASS / FAIL.
   Run: python tools/run_tests.py [project_dir] [name-filter]
   Godot is taken from $GODOT, else C:/Godot/Godot_v4.7.2-stable_win64_console.exe, else `godot` on PATH."""
import glob, os, subprocess, sys
from concurrent.futures import ThreadPoolExecutor
P = sys.argv[1] if len(sys.argv) > 1 else "."
FILTER = sys.argv[2] if len(sys.argv) > 2 else ""
GODOT = os.environ.get("GODOT") or next(
    (g for g in ["C:/Godot/Godot_v4.7.2-stable_win64_console.exe"] if os.path.exists(g)), "godot")


def run(t):
    name = os.path.basename(t)
    try:
        r = subprocess.run([GODOT, "--headless", "--path", P, "-s", "res://tests/" + name],
                           capture_output=True, text=True, encoding="utf-8", errors="replace", timeout=400)
        return name, r.stdout + r.stderr, r.returncode
    except subprocess.TimeoutExpired as e:
        return name, str(e.stdout or "") + "\nTIMEOUT", 1


bad = 0
files = [t for t in sorted(glob.glob(os.path.join(P, "tests", "test_*.gd"))) if FILTER in os.path.basename(t)]
# each test is its own process with its own save file, so a few can run side by side
with ThreadPoolExecutor(max_workers=min(4, max(1, (os.cpu_count() or 4) // 2))) as pool:
    for name, out, code in pool.map(run, files):
        lines = out.splitlines()
        fails = [l for l in lines if l.startswith("FAIL ")]
        errors = [l for l in lines if l.startswith(("SCRIPT ERROR", "ERROR:"))]
        passes = sum(l.startswith("PASS") for l in lines)
        ok = code == 0 and not fails and not errors and passes > 0
        print(f"{'ok  ' if ok else 'FAIL'} {name}: {passes} passed, {len(fails)} failed, {len(errors)} engine errors")
        for l in fails + errors[:10]:
            print("     ", l)
        if not ok and not fails and not errors:
            print("\n".join("      " + l for l in lines[-15:]))
        bad += not ok
print("ALL TESTS PASSED" if not bad else f"{bad} TEST FILE(S) FAILED")
sys.exit(1 if bad else 0)
