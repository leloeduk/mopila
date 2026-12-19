"""Affiche les statistiques des GLB (taille, triangles, nœuds, images, bornes).

Usage : python -X utf8 tool/town_import/glb_info.py <dossier ou fichiers...>
"""
from __future__ import annotations

import json
import os
import struct
import sys
from pathlib import Path

from town_maps import glb_bounds, read_glb_json


def info(path: Path) -> None:
    j = read_glb_json(path)
    acc = j.get("accessors", [])
    tris = 0
    prims = 0
    for m in j.get("meshes", []):
        for pr in m.get("primitives", []):
            prims += 1
            if "indices" in pr:
                tris += acc[pr["indices"]]["count"] // 3
            elif "POSITION" in pr["attributes"]:
                tris += acc[pr["attributes"]["POSITION"]]["count"] // 3
    mn, mx = glb_bounds(path)
    size = os.path.getsize(path) / 1048576
    dims = [mx[i] - mn[i] for i in range(3)]
    print(
        f"{size:6.1f} Mo {tris:8d} tris {len(j.get('nodes', [])):4d} n "
        f"{len(j.get('meshes', [])):3d} m {prims:5d} prim "
        f"img {len(j.get('images', []))} mat {len(j.get('materials', []))} "
        f"ext {j.get('extensionsUsed', [])} "
        f"box {dims[0]:.0f}x{dims[1]:.0f}x{dims[2]:.0f}  "
        f"{path.as_posix()}"
    )


def main() -> None:
    args = sys.argv[1:]
    files: list[Path] = []
    for a in args:
        p = Path(a)
        if p.is_dir():
            files.extend(sorted(p.rglob("*.glb")))
        else:
            files.append(p)
    for p in files:
        info(p)


if __name__ == "__main__":
    main()
