"""Builds the web app, stamps the service worker and deploys to Firebase.

Usage:
    python tool/deploy_web.py            # build + stamp + deploy hosting
    python tool/deploy_web.py --no-build # stamp + deploy an existing build
    python tool/deploy_web.py --dry      # build + stamp, no deploy

Stamping gives every deploy its own service-worker cache (so phones never
keep an old icon font or shader next to new code) and lists the files the
service worker downloads in the background at install.
"""

import json
import os
import subprocess
import sys
import time

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
WEB = os.path.join(ROOT, "build", "web")

# Downloaded in the background right after install: everything a drive needs.
# City maps are fetched when a city is chosen; the unused glTF scene and the
# licence text are never precached.
SKIP_EXT = (".fsceneb", ".map")
SKIP_NAMES = ("NOTICES",)


def run(cmd):
    print("+", " ".join(cmd))
    subprocess.run(cmd, cwd=ROOT, check=True, shell=os.name == "nt")


def precache_list():
    out = []
    base = os.path.join(WEB, "assets")
    for dirpath, _, files in os.walk(base):
        for f in files:
            path = os.path.join(dirpath, f)
            rel = os.path.relpath(path, WEB).replace(os.sep, "/")
            if f.startswith(".") or f.endswith(SKIP_EXT) or f in SKIP_NAMES or "/assets/city/" in "/" + rel:
                continue
            # The music (about 14 MB) and the 31-second countdown stream
            # when played, and are cached then; the short effects are
            # precached so alerts sound at once.
            if "/assets/audio/music/" in "/" + rel or f == "countdown.wav":
                continue
            if f.endswith(".png") and "packages/flutter_scene/assets" in rel:
                continue
            out.append(rel)
    return sorted(out)


def stamp():
    sw = os.path.join(WEB, "sw.js")
    src = open(sw, encoding="utf8").read()
    build = time.strftime("%Y%m%d%H%M%S")
    files = precache_list()
    src = src.replace("__BUILD__", build).replace("/*__PRECACHE__*/", ",".join(json.dumps(f) for f in files))
    open(sw, "w", encoding="utf8").write(src)
    print(f"sw.js stamped: build {build}, {len(files)} files precached")


def main():
    args = sys.argv[1:]
    if "--no-build" not in args:
        run(["flutter", "build", "web", "--release"])
    stamp()
    if "--dry" not in args:
        run(["firebase", "deploy", "--only", "hosting,firestore:rules,firestore:indexes", "--project", "mopila-fd7a6"])


if __name__ == "__main__":
    main()
