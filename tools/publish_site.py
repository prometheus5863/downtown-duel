"""Puts the finished page (tools/build_site.py -> export/site) online: https://prometheus5863.github.io/haldwani-crowd-planner/
     python tools/publish_site.py               the page, and the Windows program if its zip changed (python tools/build_windows.py planner)
     python tools/publish_site.py look          changes nothing: compares every file online with the one here
The page has a public repository of its own that holds only the finished files; GitHub Pages serves it, the zip is a release of it. Needs `gh auth login`.
Commits carry the GitHub name and GitHub's no-reply address, not those of whoever builds it."""
import hashlib, json, os, subprocess, sys, time, urllib.error, urllib.request
from concurrent.futures import ThreadPoolExecutor
import build_site as site
REPO, URL = "prometheus5863/haldwani-crowd-planner", "https://prometheus5863.github.io/haldwani-crowd-planner/"
ZIP = "export/haldwani-crowd-planner-windows.zip"
ABOUT = "Four events on the real map of Haldwani, worked out person by person, in 3D in the browser. A planning aid, not a certified safety check."
GIT = ["git", "--git-dir=export/site.git", "--work-tree=" + site.SITE]


def do(*a, ok=False):
    r = subprocess.run(a, capture_output=True, text=True, encoding="utf-8", errors="replace")
    if r.returncode and not ok: sys.exit("FAIL  %s\n%s" % (" ".join(a)[:160], (r.stdout + r.stderr)[-1500:]))
    return r.stdout.strip() if not r.returncode else None


def git(*a, ok=False): return do(*GIT, *a, ok=ok)
def api(path, *a, ok=False): return do("gh", "api", path, *a, ok=ok)


def look(tries=1):
    """every file as visitors get it"""
    here = [f[len(site.SITE) + 1:] for f in site.files() if not f.endswith((".nojekyll", "README.md"))]
    def one(f):
        for k in range(4):
            try:
                with urllib.request.urlopen(urllib.request.Request(URL + f, headers={"User-Agent": "page-check", "Cache-Control": "no-cache"}), timeout=60) as r: return f, r.read() == open(f"{site.SITE}/{f}", "rb").read(), r.headers.get("Content-Encoding")
            except (urllib.error.URLError, OSError) as e: why = e; time.sleep(1 + k)
        return f, False, why
    for t in range(tries):
        with ThreadPoolExecutor(8) as pool: bad = [g for g in pool.map(one, here) if not g[1] or g[2]]
        if not bad: break
        if t < tries - 1: time.sleep(20)
    print(f"online: {len(here) - len(bad)} of {len(here)} files are the same as here" + "".join(f"\n      {g}" for g in bad[:12])); return not bad


def page():
    me = json.loads(api("user")); name, mail = me["login"], "%d+%s@users.noreply.github.com" % (me["id"], me["login"])
    if do("gh", "repo", "view", REPO, ok=True) is None:
        do("gh", "repo", "create", REPO, "--public", "--description", ABOUT, "--homepage", URL, "--disable-wiki"); print("new repository:", REPO)
    if not os.path.exists("export/site.git"): do("git", "init", "-q", "-b", "main", "--bare", "export/site.git"); git("config", "core.bare", "false")
    if git("ls-remote", f"https://github.com/{REPO}.git", "main"): git("fetch", "-q", f"https://github.com/{REPO}.git", "main"); git("update-ref", "refs/heads/main", "FETCH_HEAD")
    with open("export/site.git/info/exclude", "w") as f: f.write("".join("/app/%s\n" % n for n in sorted(site.RAW)))
    git("config", "core.autocrlf", "false"); git("config", "user.name", name); git("config", "user.email", mail)
    git("add", "-A", ".")
    if git("status", "--porcelain"):
        git("commit", "-q", "-m", time.strftime("Page of %d %B %Y") + "\n\nBuilt with tools/build_site.py of prometheus5863/downtown-duel.\n\nCo-Authored-By: Claude Opus 5.6 <noreply@anthropic.com>")
        git("-c", "http.postBuffer=524288000", "push", "-q", f"https://github.com/{REPO}.git", "main"); print("sent:", git("log", "-1", "--format=%h %an %s"))
    else: print("the page online is up to date")
    if api(f"repos/{REPO}/pages", ok=True) is None: api(f"repos/{REPO}/pages", "-X", "POST", "-f", "source[branch]=main", "-f", "source[path]=/"); print("GitHub Pages switched on")


def program():
    want = hashlib.sha256(open(ZIP, "rb").read()).hexdigest(); there = do("gh", "release", "view", "windows", "--repo", REPO, "--json", "assets", ok=True)
    if there is None:
        do("gh", "release", "create", "windows", ZIP, "--repo", REPO, "--title", "Haldwani Crowd Planner for Windows", "--latest", "--notes",
           f"Unpack the zip and start `Haldwani Crowd Planner.exe`; nothing is installed. For 64-bit Windows 10 or 11 and a graphics card with Vulkan.\n\nWindows warns about an unknown publisher because the program isn't signed: choose *More info*, then *Run anyway*.\n\nIt is a planning aid, not a certified safety check and not a permission. [The page]({URL}) · [Handbook](https://github.com/prometheus5863/downtown-duel/blob/main/docs/PLANNER.md)")
        print("release made with", os.path.basename(ZIP))
    elif not any(a["name"] == os.path.basename(ZIP) and a.get("digest") == "sha256:" + want for a in json.loads(there)["assets"]):
        do("gh", "release", "upload", "windows", ZIP, "--repo", REPO, "--clobber"); print("release: new zip")
    else: print("release: the zip online is up to date")


if __name__ == "__main__":
    if "look" in sys.argv: sys.exit(0 if look() else 1)
    site.check(); page(); program()
    for k in range(90):                                                                         # GitHub needs a minute or two, at most ten
        s = json.loads(api(f"repos/{REPO}/pages/builds/latest", ok=True) or "{}")
        if s.get("status") == "built" and s.get("commit") == git("rev-parse", "main"): break
        if s.get("status") == "errored": sys.exit("FAIL  GitHub Pages: %s" % s.get("error"))
        time.sleep(8)
    print("GitHub Pages:", s.get("status"), "after", round((s.get("duration") or 0) / 1000), "s")
    sys.exit(0 if look(6) else 1)
