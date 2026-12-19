"""Découpe RN1.glb (maquette town, 118 Mo) en secteurs de 10 km.

Chaque secteur = 1 tronçon de route « RN1 km X » + les dalles de terrain MNT
les plus proches de ce tronçon. Sortie :
  assets/town/rn1/secteur_00.glb .. secteur_57.glb
  assets/city/rn1_index.json

Usage : python tool/town_import/rn1_split.py
"""
from __future__ import annotations

import copy
import json
import shutil
import struct
import sys
from pathlib import Path

import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parent))
from glb_split import split_glb  # noqa: E402

ROOT = Path(__file__).resolve().parents[2]
TOWN = ROOT / "tool" / "town" / "RN1"
OUT_DIR = ROOT / "assets" / "town" / "rn1"
INDEX = ROOT / "assets" / "city" / "rn1_index.json"
SECTOR_KM = 10


def read_glb(path: Path):
    data = path.read_bytes()
    magic, ver, total = struct.unpack_from("<III", data, 0)
    if magic != 0x46546C67 or ver != 2:
        raise SystemExit(f"GLB invalide : {path}")
    off = 12
    doc = None
    binary = b""
    while off < total:
        clen, ctype = struct.unpack_from("<II", data, off)
        chunk = data[off + 8 : off + 8 + clen]
        if ctype == 0x4E4F534A:
            doc = json.loads(chunk)
        elif ctype == 0x004E4942:
            binary = chunk
        off += 8 + clen
    return doc, binary


def write_glb(path: Path, doc: dict, binary: bytes) -> None:
    js = json.dumps(doc, ensure_ascii=False, separators=(",", ":")).encode("utf-8")
    js += b" " * ((4 - len(js) % 4) % 4)
    binary = binary + b"\x00" * ((4 - len(binary) % 4) % 4)
    doc["buffers"] = [{"byteLength": len(binary)}]
    js = json.dumps(doc, ensure_ascii=False, separators=(",", ":")).encode("utf-8")
    js += b" " * ((4 - len(js) % 4) % 4)
    total = 12 + 8 + len(js) + 8 + len(binary)
    path.parent.mkdir(parents=True, exist_ok=True)
    with open(path, "wb") as f:
        f.write(struct.pack("<III", 0x46546C67, 2, total))
        f.write(struct.pack("<II", len(js), 0x4E4F534A))
        f.write(js)
        f.write(struct.pack("<II", len(binary), 0x004E4942))
        f.write(binary)


def extract(src: dict, src_bin: bytes, node_ids: list[int]) -> tuple[dict, bytes]:
    out = {
        "asset": copy.deepcopy(src["asset"]),
        "scene": 0,
        "scenes": [{"nodes": []}],
        "nodes": [],
        "meshes": [],
        "materials": [],
        "accessors": [],
        "bufferViews": [],
    }
    out_bin = bytearray()
    mat_map: dict[int, int] = {}
    acc_map: dict[int, int] = {}
    bv_map: dict[int, int] = {}

    def copy_acc(ai: int) -> int:
        if ai in acc_map:
            return acc_map[ai]
        a = copy.deepcopy(src["accessors"][ai])
        bv_src = a.get("bufferView")
        if bv_src is not None:
            if bv_src not in bv_map:
                bv = copy.deepcopy(src["bufferViews"][bv_src])
                start = bv.get("byteOffset", 0)
                length = bv["byteLength"]
                while len(out_bin) % 4:
                    out_bin.append(0)
                bv["buffer"] = 0
                bv["byteOffset"] = len(out_bin)
                out_bin.extend(src_bin[start : start + length])
                bv_map[bv_src] = len(out["bufferViews"])
                out["bufferViews"].append(bv)
            a["bufferView"] = bv_map[bv_src]
        acc_map[ai] = len(out["accessors"])
        out["accessors"].append(a)
        return acc_map[ai]

    def copy_mat(mi: int | None) -> int | None:
        if mi is None:
            return None
        if mi not in mat_map:
            mat_map[mi] = len(out["materials"])
            out["materials"].append(copy.deepcopy(src["materials"][mi]))
        return mat_map[mi]

    for ni in node_ids:
        n = src["nodes"][ni]
        nn = {k: copy.deepcopy(v) for k, v in n.items() if k not in ("children", "mesh")}
        if "mesh" in n:
            m = src["meshes"][n["mesh"]]
            nm = {"primitives": []}
            if "name" in m:
                nm["name"] = m["name"]
            for pr in m["primitives"]:
                np_ = {"attributes": {}, "mode": pr.get("mode", 4)}
                for k, ai in pr["attributes"].items():
                    np_["attributes"][k] = copy_acc(ai)
                if "indices" in pr:
                    np_["indices"] = copy_acc(pr["indices"])
                mat = copy_mat(pr.get("material"))
                if mat is not None:
                    np_["material"] = mat
                nm["primitives"].append(np_)
            nn["mesh"] = len(out["meshes"])
            out["meshes"].append(nm)
        out["scenes"][0]["nodes"].append(len(out["nodes"]))
        out["nodes"].append(nn)
    return out, bytes(out_bin)


def _interp(route: np.ndarray, dist: float) -> np.ndarray:
    """Point de la route (x est, y nord, altitude) à [dist] mètres."""
    s = route[:, 0]
    d = min(max(dist, float(s[0])), float(s[-1]))
    i = int(np.searchsorted(s, d))
    i = min(max(i, 1), len(s) - 1)
    a, b = route[i - 1], route[i]
    t = 0.0 if b[0] == a[0] else (d - a[0]) / (b[0] - a[0])
    return a[1:] + (b[1:] - a[1:]) * t


# Distance réelle le long de la RN1 (route.npy) des arrêts, en km : la
# première partie est le début du ruban, puis chaque ville projetée sur le tracé.
STOPS_KM = [0.3, 35.1, 127.0, 166.1, 213.3, 239.3, 271.3, 374.6, 410.1, 575.5]


def main() -> None:
    src, src_bin = read_glb(TOWN / "RN1.glb")
    nodes = src["nodes"]
    # Route : km -> position monde glTF (x, z=-nord).
    route = np.load(TOWN / "route.npy")  # mètres, x est, y nord, altitude
    rk = route[:, 0] / 1000.0
    rx = route[:, 1]
    ry = route[:, 2]
    rz = -ry
    road_nodes: dict[int, int] = {}
    mnt_nodes: list[int] = []
    for i, n in enumerate(nodes):
        name = n.get("name", "")
        if name.startswith("RN1 km "):
            km = float(name.split()[2])
            road_nodes[int(round(km / SECTOR_KM))] = i
        elif name.startswith("MNT "):
            mnt_nodes.append(i)
    n_sectors = max(road_nodes) + 1
    route_km1 = float(route[-1, 0]) / 1000.0
    print(f"route : {len(road_nodes)} tronçons de {SECTOR_KM} km, {len(mnt_nodes)} dalles MNT")

    # Assigne chaque dalle MNT au km de route le plus proche (centre de la dalle).
    assignment: dict[int, list[int]] = {s: [] for s in range(n_sectors)}
    step = max(1, len(route) // 3000)
    for ni in mnt_nodes:
        t = nodes[ni]["translation"]
        cx, cz = t[0] + 600.0, t[2] - 600.0
        d2 = (rx[::step] - cx) ** 2 + (rz[::step] - cz) ** 2
        km = float(rk[::step][int(d2.argmin())])
        s = min(n_sectors - 1, max(0, int(km // SECTOR_KM)))
        assignment[s].append(ni)

    if OUT_DIR.exists():
        shutil.rmtree(OUT_DIR)
    OUT_DIR.mkdir(parents=True)
    sectors = []
    total = 0
    for s in range(n_sectors):
        # Le ruban routier de la maquette n'est pas repris : la route jouable
        # est celle du jeu (tripMap). On ne garde que le terrain MNT.
        ids = assignment[s]
        doc, binary = extract(src, src_bin, ids)
        doc["scenes"][0]["name"] = f"RN1 secteur {s * SECTOR_KM:03d}-{(s + 1) * SECTOR_KM:03d} km"
        path = OUT_DIR / f"secteur_{s:02d}.glb"
        write_glb(path, doc, binary)
        total += path.stat().st_size
        # Repère du secteur : début du ruban (km0), direction du tronçon réel
        # et emprise du terrain dans ce repère (abscisse le long, écart latéral
        # positif à droite), pour poser le diorama à côté de la route du jeu.
        km0 = float(s * SECTOR_KM)
        km1 = min(float((s + 1) * SECTOR_KM), route_km1)
        a0 = _interp(route, km0 * 1000.0)
        a1 = _interp(route, km1 * 1000.0)
        sx, sz = float(a0[0]), float(a0[1])
        dx, dz = float(a1[0] - a0[0]), float(a1[1] - a0[1])
        ln = max(1e-6, (dx * dx + dz * dz) ** 0.5)
        fx, fz = dx / ln, dz / ln
        rtx, rtz = fz, -fx
        along0 = lat0 = float("inf")
        along1 = lat1 = float("-inf")
        tris = 0
        for ni in ids:
            t = nodes[ni]["translation"]
            tx, tz = float(t[0]), -float(t[2])
            for cx in (tx, tx + 1200.0):
                for cz in (tz, tz + 1200.0):
                    ux, uz = cx - sx, cz - sz
                    al = ux * fx + uz * fz
                    la = ux * rtx + uz * rtz
                    along0, along1 = min(along0, al), max(along1, al)
                    lat0, lat1 = min(lat0, la), max(lat1, la)
            m = src["meshes"][nodes[ni]["mesh"]]["primitives"][0]
            if "indices" in m:
                tris += int(src["accessors"][m["indices"]]["count"]) // 3
        alt = float(_interp(route, (km0 + km1) * 500.0)[2])
        sectors.append({
            "file": f"assets/town/rn1/secteur_{s:02d}.glb",
            "km0": int(km0),
            "km1": round(km1, 3),
            "start": [round(sx, 3), round(sz, 3)],
            "mid": [round((sx + float(a1[0])) / 2, 3), round((sz + float(a1[1])) / 2, 3)],
            "fwd": [round(fx, 5), round(fz, 5)],
            "along": [round(along0, 1), round(along1, 1)],
            "lat": [round(lat0, 1), round(lat1, 1)],
            "alt": round(alt, 2),
            "mnt": len(ids),
            "tris": tris,
        })
    doc = {
        "origin": [-4.8, 11.85],
        "stopsKm": STOPS_KM,
        "sectors": sectors,
    }
    INDEX.write_text(json.dumps(doc, separators=(",", ":")), encoding="utf-8")
    max_sz = max((OUT_DIR / f"secteur_{s:02d}.glb").stat().st_size for s in range(n_sectors))
    print(f"{n_sectors} secteurs (terrain seul) : {total / 1e6:.1f} Mo (max {max_sz / 1048576:.2f} Mio) -> {OUT_DIR.relative_to(ROOT)}")
    print(f"index : {INDEX.relative_to(ROOT)}")

    # Mayombe : seul le terrain forestier (Prairie/Foret) est gardé, découpé en
    # morceaux spatiaux (module 2,6 km centré, km 136).
    may = TOWN / "Mayombe.glb"
    if may.exists():
        chunks = split_glb(
            may,
            OUT_DIR,
            "mayombe",
            int(2.5 * 1024 * 1024),
            keep_materials={"Foret", "Prairie"},
        )
        for c in chunks:
            c["file"] = f"assets/town/rn1/{c['file'].name}"
        doc = json.loads(INDEX.read_text(encoding="utf-8"))
        doc["mayombe"] = {
            "km": 136,
            "chunks": [{k: c[k] for k in ("file", "min", "max", "size", "tris", "part", "parts")} for c in chunks],
        }
        INDEX.write_text(json.dumps(doc, separators=(",", ":")), encoding="utf-8")
        sizes = ", ".join(format(c["size"] / 1048576, ".1f") for c in chunks)
        print(f"mayombe (terrain seul) : {len(chunks)} morceaux ({sizes} Mio)")


if __name__ == "__main__":
    sys.exit(main())
