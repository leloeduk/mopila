"""Copie les cartes de la maquette `town` dans `mopila` et écrit l'index.

- Tuiles de Pointe-Noire : `tool/town/POINTE_NOIRE/*/Modeles/*.glb`
  -> `assets/town/pointe_noire/<ARRONDISSEMENT>/Modeles/<fichier>.glb`
  (la tuile de la gare est évidée pour ne pas recouvrir le modèle Gare_CFCO).
- Quartiers (Marché, Boulevard, Port, Aéroport, Mairie, Gare/Avenue 4K) :
  `tool/town/PN_*/*.glb` -> `assets/town/quartiers/PN_*/*.glb`
  (les GLB lourds sont découpés en morceaux spatiaux < 7,5 Mio).
- Index : `assets/city/town_index.json` (positions en mètres repère town :
  X est, Y haut, Z sud ; origine 4,8° S / 11,85° E), avec les zones de
  déclenchement des quartiers et les rectangles de couverture.

Usage : python tool/town_import/town_maps.py
"""
from __future__ import annotations

import json
import shutil
import struct
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(Path(__file__).resolve().parent))
from glb_split import DEFAULT_MAX_BYTES, carve_glb, split_glb  # noqa: E402

TOWN = ROOT / "tool" / "town"
SRC = Path(r"C:\Users\LeloEduk\Documents\ChatGPT\town")
OUT_TILES = ROOT / "assets" / "town" / "pointe_noire"
OUT_QUARTIERS = ROOT / "assets" / "town" / "quartiers"
INDEX = ROOT / "assets" / "city" / "town_index.json"
SPLIT_ABOVE = int(7.5 * 1024 * 1024)

# Origines des quartiers (placement.json de la maquette, en mètres glTF).
QUARTIERS: dict[str, dict] = {
    "PN_MARCHE": {"origin": [1883.22, 0, -1557.52], "radius": 700},
    "PN_BOULEVARD": {"origin": [-203.15, 0, -229.64], "radius": 700},
    "PN_PORT": {"origin": [-2400, 0, -2384.44], "radius": 900},
    "PN_AERO": {"origin": [3636, 0, 1814], "radius": 900},
    "PN_MAIRIE": {"origin": [-203.15, 0, -229.64], "radius": 700},
}

# Sites : rectangles en repère glTF monde (x est, z sud, mètres).
#   trigger : zone où le site s'active ;
#   leave   : zone où il reste actif (hystérésis) ;
#   cover   : rectangle dont les tuiles de bâti de base sont masquées tant que
#             le site (sa couche de contexte) est actif ;
#   anchor  : point de référence pour départager deux sites du même groupe.
SITES: dict[str, dict] = {
    "PN_MARCHE": {
        "anchor": [1883.22, -1557.52],
        "trigger": [1638, -1817, 2134, -1325],
        "leave": [1568, -1887, 2204, -1255],
        "cover": [1300, -2300, 3100, -1050],
        "conflict": None,
        "detail_radius": 240,
    },
    "PN_BOULEVARD": {
        "anchor": [-203.15, -229.64],
        "trigger": [-580, -522, 223, 30],
        "leave": [-650, -592, 293, 100],
        "cover": [-900, -900, 900, 0],
        "conflict": "centre",
        "detail_radius": 260,
    },
    "PN_MAIRIE": {
        "anchor": [-477.5, -133.0],
        "trigger": [-753, -367, -202, 101],
        "leave": [-823, -437, -132, 171],
        "cover": [-900, -900, 0, 0],
        "conflict": "centre",
        "detail_radius": 260,
    },
    "PN_PORT": {
        "anchor": [-2400.0, -2384.44],
        "trigger": [-2925, -2980, -1868, -2134],
        "leave": [-2995, -3050, -1798, -2064],
        "cover": [-3600, -3100, -1000, -600],
        "conflict": None,
        "detail_radius": 260,
    },
    "PN_AERO": {
        "anchor": [3636.0, 1814.0],
        "trigger": [3274, 1338, 4100, 2202],
        "leave": [3204, 1268, 4170, 2272],
        "cover": [3000, 300, 4700, 3000],
        "conflict": None,
        "detail_radius": 280,
    },
    "PN_GARE": {
        "anchor": [-1090.761, 145.216],
        "trigger": [-1645, -408, -536, 698],
        "leave": [-1725, -488, -456, 778],
        "cover": None,
        "conflict": None,
        "detail_radius": 320,
    },
    "PN_AVENUE": {
        "anchor": [300.5, 294.23],
        "trigger": [149, 138, 482, 460],
        "leave": [89, 78, 542, 520],
        "cover": None,
        "conflict": None,
        "detail_radius": 220,
    },
}

# Couches de contexte : elles remplacent les tuiles de base sous `cover`.
CONTEXT_FILES = {
    "PN_MARCHE": {"Quartier.glb"},
    "PN_BOULEVARD": {"Quartier.glb"},
    "PN_MAIRIE": {"Centre.glb"},
    "PN_PORT": {"Sol.glb"},
    "PN_AERO": {"Site.glb"},
}
SITE_OF = {"PN_4K": "PN_GARE"}
LOD_OF = {"Gare_CFCO.glb": 0, "Gare_LOD1.glb": 1}
RADIUS_OF = {"Gare_CFCO.glb": 320.0, "Gare_LOD1.glb": 600.0, "Avenue.glb": 220.0}


def read_glb_json(path: Path) -> dict:
    with open(path, "rb") as f:
        magic, ver, length = struct.unpack("<III", f.read(12))
        if magic != 0x46546C67:
            raise ValueError(f"pas un GLB : {path}")
        clen, ctype = struct.unpack("<II", f.read(8))
        return json.loads(f.read(clen))


def _mat_mul(a, b):
    return [[sum(a[i][k] * b[k][j] for k in range(4)) for j in range(4)] for i in range(4)]


def _node_matrix(n: dict):
    if "matrix" in n:
        m = n["matrix"]
        return [[m[j * 4 + i] for j in range(4)] for i in range(4)]
    tx, ty, tz = n.get("translation", [0, 0, 0])
    sx, sy, sz = n.get("scale", [1, 1, 1])
    x, y, z, w = n.get("rotation", [0, 0, 0, 1])
    r = [
        [1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w)],
        [2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w)],
        [2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)],
    ]
    return [
        [r[0][0] * sx, r[0][1] * sy, r[0][2] * sz, tx],
        [r[1][0] * sx, r[1][1] * sy, r[1][2] * sz, ty],
        [r[2][0] * sx, r[2][1] * sy, r[2][2] * sz, tz],
        [0, 0, 0, 1],
    ]


def glb_bounds(path: Path) -> tuple[list[float], list[float]]:
    """Bornes locales du GLB après transformations des nœuds."""
    j = read_glb_json(path)
    acc = j.get("accessors", [])
    meshes = j.get("meshes", [])
    nodes = j.get("nodes", [])
    mn = [1e30] * 3
    mx = [-1e30] * 3

    def walk(i: int, parent) -> None:
        n = nodes[i]
        m = _mat_mul(parent, _node_matrix(n))
        if "mesh" in n:
            for pr in meshes[n["mesh"]].get("primitives", []):
                a = acc[pr["attributes"]["POSITION"]]
                lo, hi = a["min"], a["max"]
                for cx in (lo[0], hi[0]):
                    for cy in (lo[1], hi[1]):
                        for cz in (lo[2], hi[2]):
                            p = [sum(m[r][c] * v for c, v in enumerate((cx, cy, cz, 1.0))) for r in range(3)]
                            for k in range(3):
                                mn[k] = min(mn[k], p[k])
                                mx[k] = max(mx[k], p[k])
        for c in n.get("children", []):
            walk(c, m)

    scene = j.get("scenes", [{}])[j.get("scene", 0)]
    ident = [[1.0 if r == c else 0.0 for c in range(4)] for r in range(4)]
    for r in scene.get("nodes", []):
        walk(r, ident)
    return mn, mx


def _gare_world_bounds() -> tuple[float, float, float, float]:
    p4k = json.loads((SRC / "PN_4K" / "placement.json").read_text(encoding="utf-8"))
    t = p4k["gare"]["translation"]
    mn, mx = glb_bounds(TOWN / "PN_4K" / "Gare_CFCO.glb")
    return (t[0] + mn[0], t[2] + mn[2], t[0] + mx[0], t[2] + mx[2])


def copy_tiles() -> list[dict]:
    src_root = TOWN / "POINTE_NOIRE"
    tuiles = json.loads((src_root / "tuiles.json").read_text(encoding="utf-8"))
    if OUT_TILES.exists():
        shutil.rmtree(OUT_TILES)
    OUT_TILES.mkdir(parents=True)
    tiles: dict[tuple[int, int], dict] = {}
    copied = 0
    for e in tuiles:
        rel = e["path"]  # ARRONDISSEMENT_xx/Modeles/ix_iz_LODn.glb
        base = Path(rel).name  # ix_iz_LODn.glb
        name = base.rsplit("_LOD", 1)[0]
        ix, iz = (int(v) for v in name.split("_"))
        lod = int(e["lod"])
        dst = OUT_TILES / rel
        dst.parent.mkdir(parents=True, exist_ok=True)
        shutil.copy2(src_root / rel, dst)
        copied += 1
        t = tiles.setdefault((ix, iz), {"ix": ix, "iz": iz, "origin": e["origin"], "lod0": [], "lod1": []})
        if t["origin"] != e["origin"]:
            raise SystemExit(f"origine incohérente pour la tuile {name}: {t['origin']} vs {e['origin']}")
        t[f"lod{lod}"].append("assets/town/pointe_noire/" + rel)
    # Évide la tuile de la gare sous l'emprise du modèle Gare_CFCO.
    gx0, gz0, gx1, gz1 = _gare_world_bounds()
    margin = 2.0
    key = None
    for k, t in tiles.items():
        ox, _, oz = t["origin"]
        if ox - 500 <= gx0 and gx1 <= ox + 500 and oz - 500 <= gz0 and gz1 <= oz + 500:
            key = k
            break
    if key is not None:
        t = tiles[key]
        ox, _, oz = t["origin"]
        xmin, zmin, xmax, zmax = gx0 - ox - margin, gz0 - oz - margin, gx1 - ox + margin, gz1 - oz + margin
        for p in t["lod0"] + t["lod1"]:
            dst = ROOT / p
            n = carve_glb(dst, dst, xmin, zmin, xmax, zmax)
            print(f"  tuile gare {dst.name} : {n} triangles retirés")
    else:
        print("  ! aucune tuile trouvée sous la gare")
    out = sorted(tiles.values(), key=lambda t: (t["iz"], t["ix"]))
    print(f"tuiles Pointe-Noire : {copied} GLB, {len(out)} tuiles 1 km")
    return out


def copy_quartiers() -> tuple[list[dict], list[dict]]:
    if OUT_QUARTIERS.exists():
        shutil.rmtree(OUT_QUARTIERS)
    OUT_QUARTIERS.mkdir(parents=True)
    layers_out: list[dict] = []
    p4k = None
    p4k_path = SRC / "PN_4K" / "placement.json"
    if p4k_path.exists():
        p4k = json.loads(p4k_path.read_text(encoding="utf-8"))
    fallback_4k = {
        "gare": {"translation": [-1090.76143388, 0, 145.21601197], "lod": ["Gare_CFCO.glb", "Gare_LOD1.glb", "Gare_LOD2.glb"]},
        "avenue": {"translation": [300.5, 0, 294.23], "lod": ["Avenue.glb"]},
    }
    if p4k is None:
        p4k = fallback_4k
    groups: list[tuple[str, str, str, list[float], list[str], int]] = []
    # (dossier source, site, groupe, translation gltf, fichiers, lod de base)
    g = p4k["gare"]
    groups.append(("PN_4K", "PN_GARE", "gare_cfco", g["translation"], g["lod"][:2], 0))
    a = p4k["avenue"]
    groups.append(("PN_4K", "PN_AVENUE", "avenue_4k", a["translation"], a["lod"][:1], -1))
    for site, meta in QUARTIERS.items():
        origin = meta["origin"]
        pl_path = SRC / site / "placement.json"
        names: list[str] = []
        if pl_path.exists():
            pl = json.loads(pl_path.read_text(encoding="utf-8"))
            names = sorted(pl.get("layers", {}).keys())
        if not names:
            names = sorted(p.name for p in (TOWN / site).glob("*.glb") if p.name not in ("Gare_collision.glb",))
        for n in names:
            if n == "Gare_collision.glb":
                continue
            groups.append((site, site, site.lower().replace("pn_", "") + "_" + n.replace(".glb", "").lower(), origin, [n], -1))
    for folder, site, group, origin, files, base_lod in groups:
        site_meta = SITES[site]
        ox, oy, oz = (float(v) for v in origin)
        for i, fname in enumerate(files):
            src = TOWN / folder / fname
            if not src.exists():
                print(f"  ! absent : {src}")
                continue
            dst_dir = OUT_QUARTIERS / folder
            dst_dir.mkdir(parents=True, exist_ok=True)
            kind = "context" if fname in CONTEXT_FILES.get(folder, set()) else "detail"
            lod = LOD_OF.get(fname, base_lod + i if base_lod >= 0 else -1)
            radius = RADIUS_OF.get(fname, float(site_meta["detail_radius"]))
            if src.stat().st_size > SPLIT_ABOVE:
                chunks = split_glb(src, dst_dir, Path(fname).stem, DEFAULT_MAX_BYTES)
                for c in chunks:
                    layers_out.append({
                        "file": "assets/town/quartiers/" + folder + "/" + c["file"].name,
                        "group": group,
                        "site": site,
                        "kind": kind,
                        "lod": lod,
                        "radius": radius,
                        "origin": [ox, oy, oz],
                        "min": c["min"],
                        "max": c["max"],
                        "size": c["size"],
                        "part": c["part"],
                        "parts": c["parts"],
                    })
                sizes = ", ".join(f"{c['size'] / 1048576:.1f}" for c in chunks)
                print(f"  {folder}/{fname} : {len(chunks)} morceaux ({sizes} Mio)")
            else:
                dst = dst_dir / fname
                shutil.copy2(src, dst)
                mn, mx = glb_bounds(src)
                layers_out.append({
                    "file": "assets/town/quartiers/" + folder + "/" + fname,
                    "group": group,
                    "site": site,
                    "kind": kind,
                    "lod": lod,
                    "radius": radius,
                    "origin": [ox, oy, oz],
                    "min": mn,
                    "max": mx,
                    "size": src.stat().st_size,
                    "part": 0,
                    "parts": 1,
                })
    sites_out = []
    for sid, m in SITES.items():
        e = {"id": sid, "anchor": m["anchor"], "trigger": m["trigger"], "leave": m["leave"]}
        if m.get("cover"):
            e["cover"] = m["cover"]
        if m.get("conflict"):
            e["conflict"] = m["conflict"]
        sites_out.append(e)
    print(f"quartiers : {len(layers_out)} entrées GLB (morceaux compris)")
    return layers_out, sites_out


def main() -> None:
    tiles = copy_tiles()
    layers, sites = copy_quartiers()
    INDEX.parent.mkdir(parents=True, exist_ok=True)
    doc = {
        "source": "town (maquette Pointe-Noire + RN1)",
        "origin": [-4.8, 11.85],
        "tiles": tiles,
        "quartier_layers": layers,
        "sites": sites,
    }
    INDEX.write_text(json.dumps(doc, ensure_ascii=False, separators=(",", ":")), encoding="utf-8")
    print(f"index : {INDEX.relative_to(ROOT)} ({INDEX.stat().st_size / 1024:.0f} Ko)")


if __name__ == "__main__":
    sys.exit(main())
