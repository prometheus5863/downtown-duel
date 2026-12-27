"""The film and the pictures of the web page, made by the Windows program itself (tools/plan/film.gd): python tools/plan/film.py [only what is named: film ramlila cover …]
Needs a graphics card, ffmpeg and about three minutes. Out come export/site/media/ and export/site/app/cover.jpg."""
import os, shutil, subprocess, sys, tempfile
from PIL import Image
GODOT = os.environ.get("GODOT", r"C:\Godot\Godot_v4.7.2-stable_win64_console.exe")
STILLS = {"ramlila": (960, 540), "bazaar": (960, 540), "stadium": (960, 540), "gaula": (960, 540), "cover": (1440, 810)}
want = sys.argv[1:]
work = os.environ.get("FILM") or tempfile.mkdtemp(prefix="film"); os.makedirs(work, exist_ok=True); out = "export/site/media"; os.makedirs(out, exist_ok=True); os.makedirs("export/site/app", exist_ok=True)
if not os.environ.get("FILM"):
    only = [] if not want else (["0", "1", "2", "3", "4"] if "film" in want else []) + [w for w in want if w in STILLS]
    subprocess.run([sys.executable, "tools/quiet.py", GODOT, "--path", ".", "-s", "tools/plan/film.gd", *(["--", *only] if only else [])], env={**os.environ, "SHOT": work, "SIZE": "1600x900"}, check=True, timeout=560, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
for name, size in STILLS.items():
    if os.path.exists(f"{work}/{name}.jpg"):
        i = Image.open(f"{work}/{name}.jpg").convert("RGB"); to = "export/site/app/cover.jpg" if name == "cover" else f"{out}/{name}.jpg"
        i.resize(size, Image.LANCZOS).save(to, quality=80, optimize=True, progressive=True); print(to, os.path.getsize(to) // 1000, "KB")
        if name == "ramlila":                                        # what a messenger shows beside the link: 1200 x 630
            w = i.width; h = round(w * 630 / 1200); t = (i.height - h) // 2; i.crop((0, t, w, t + h)).resize((1200, 630), Image.LANCZOS).save(f"{out}/link.jpg", quality=80, optimize=True, progressive=True)
frames = sorted(f for f in os.listdir(work) if f[:4].isdigit())
if len(frames) > 600:
    i = Image.open(f"{work}/{frames[0]}").convert("RGB"); i.resize((1280, 720), Image.LANCZOS).save(f"{out}/film.jpg", quality=78, optimize=True, progressive=True)
    Image.open(f"{work}/{frames[int(14.2 * 30)]}").convert("RGB").resize((1280, 720), Image.LANCZOS).save(f"{out}/people.jpg", quality=80, optimize=True, progressive=True)
    jobs = [subprocess.Popen(["ffmpeg", "-y", "-loglevel", "error", "-framerate", "30", "-i", f"{work}/%04d.jpg", "-vf", f"scale={w}:-2:flags=lanczos", "-c:v", "libx264", "-preset", "slow", "-crf", str(crf), "-maxrate", rate, "-bufsize", "8M", "-pix_fmt", "yuv420p", "-movflags", "+faststart", "-an", f"{out}/{name}"])
        for name, w, crf, rate in (("film.mp4", 1280, 27, "2600k"), ("film-small.mp4", 854, 28, "1100k"))]
    assert not any(j.wait() for j in jobs), "ffmpeg failed"
    for f in ("film.mp4", "film-small.mp4", "film.jpg", "people.jpg"): print(f, round(os.path.getsize(f"{out}/{f}") / 1e6, 2), "MB")
if not os.environ.get("FILM"): shutil.rmtree(work)
