"""Découpe un GLB (triangles) en morceaux spatiaux sous une taille limite.

Les transformations des nœuds sont cuites dans les sommets (coordonnées du
repère local du fichier, donc compatibles avec les origins de placement déjà
utilisés par town_index.json). Adapté aux GLB de la maquette town : triangles
(indexés ou non), attributs POSITION/NORMAL/TEXCOORD_0, matériaux et textures
simples, pas d'animations ni de skins. Chaque morceau ne recopie que les
matériaux et images qu'il utilise réellement.

Usage : python tool/town_import/glb_split.py SRC.glb OUT_DIR STEM [--max-mb 7.5]
"""
from __future__ import annotations

import copy
import json
import struct
import sys
from pathlib import Path

import numpy as np

COMP = {5120: np.int8, 5121: np.uint8, 5122: np.int16, 5123: np.uint16, 5125: np.uint32, 5126: np.float32}
CTYPE = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT2": 4, "MAT3": 9, "MAT4": 16}
MIB = 1024 * 1024
DEFAULT_MAX_BYTES = int(7.5 * MIB)


def read_glb(path: Path) -> tuple[dict, bytes]:
    data = path.read_bytes()
    magic, ver, _total = struct.unpack_from("<III", data, 0)
    if magic != 0x46546C67 or ver != 2:
        raise ValueError(f"GLB invalide : {path}")
    off = 12
    doc = None
    bin_ = b""
    while off + 8 <= len(data):
        clen, ctype = struct.unpack_from("<II", data, off)
        chunk = data[off + 8 : off + 8 + clen]
        if ctype == 0x4E4F534A:
            doc = json.loads(chunk)
        elif ctype == 0x004E4942:
            bin_ = chunk
        off += 8 + clen
    if doc is None:
        raise ValueError(f"JSON absent : {path}")
    return doc, bin_


def write_glb(path: Path, doc: dict, bin_: bytes) -> None:
    bin_ = bytes(bin_) + b"\x00" * ((4 - len(bin_) % 4) % 4)
    doc["buffers"] = [{"byteLength": len(bin_)}]
    js = json.dumps(doc, ensure_ascii=False, separators=(",", ":")).encode("utf-8")
    js += b" " * ((4 - len(js) % 4) % 4)
    total = 12 + 8 + len(js) + 8 + len(bin_)
    path.parent.mkdir(parents=True, exist_ok=True)
    with open(path, "wb") as f:
        f.write(struct.pack("<III", 0x46546C67, 2, total))
        f.write(struct.pack("<II", len(js), 0x4E4F534A))
        f.write(js)
        f.write(struct.pack("<II", len(bin_), 0x004E4942))
        f.write(bin_)


def accessor_array(doc: dict, bin_: bytes, ai: int) -> np.ndarray:
    a = doc["accessors"][ai]
    bv = doc["bufferViews"][a["bufferView"]]
    dt = np.dtype(COMP[a["componentType"]]).newbyteorder("<")
    n = CTYPE[a["type"]]
    count = a["count"]
    start = bv.get("byteOffset", 0) + a.get("byteOffset", 0)
    item = dt.itemsize * n
    stride = bv.get("byteStride", item)
    if stride != item:
        raw = np.frombuffer(bin_, dtype=np.uint8, count=count * stride, offset=start).reshape(count, stride)
        arr = np.frombuffer(raw[:, :item].copy().tobytes(), dtype=dt).reshape(count, n)
    else:
        arr = np.frombuffer(bin_, dtype=dt, count=count * n, offset=start).reshape(count, n)
    return arr.reshape(count) if n == 1 else arr


def node_matrix(n: dict) -> np.ndarray:
    if "matrix" in n:
        return np.array(n["matrix"], dtype=np.float64).reshape(4, 4).T
    t = np.array(n.get("translation", [0, 0, 0]), dtype=np.float64)
    s = np.array(n.get("scale", [1, 1, 1]), dtype=np.float64)
    x, y, z, w = n.get("rotation", [0, 0, 0, 1])
    r = np.array(
        [
            [1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w)],
            [2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w)],
            [2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)],
        ],
        dtype=np.float64,
    )
    m = np.eye(4)
    m[:3, :3] = r * s[None, :]
    m[:3, 3] = t
    return m


def world_matrices(doc: dict) -> dict[int, np.ndarray]:
    nodes = doc.get("nodes", [])
    out: dict[int, np.ndarray] = {}

    def walk(i: int, parent: np.ndarray) -> None:
        m = parent @ node_matrix(nodes[i])
        out[i] = m
        for c in nodes[i].get("children", []):
            walk(c, m)

    ident = np.eye(4)
    scenes = doc.get("scenes") or [{"nodes": list(range(len(nodes)))}]
    for r in scenes[doc.get("scene", 0)].get("nodes", []):
        walk(r, ident)
    return out


class _Prim:
    """Géométrie monde d'une primitive (un nœud + une primitive)."""

    def __init__(self, node_key, node_name: str, src_prim: dict, attrs: dict[str, np.ndarray], meta: dict, indices: np.ndarray, centroids: np.ndarray):
        self.node_key = node_key
        self.node_name = node_name
        self.src_prim = src_prim
        self.attrs = attrs
        self.meta = meta
        self.indices = indices  # (ntri, 3) int64 locaux à la primitive
        self.centroids = centroids  # (ntri, 2) x,z monde
        self.material = src_prim.get("material")
        self.force_u32 = bool(indices.max() > 65534) if len(indices) else False


def _collect_prims(doc: dict, bin_: bytes, keep_materials: set[str] | None = None) -> list[_Prim]:
    nodes = doc.get("nodes", [])
    wm = world_matrices(doc)
    mats = doc.get("materials", [])
    prims: list[_Prim] = []
    for ni, n in enumerate(nodes):
        if "mesh" not in n:
            continue
        m = wm.get(ni, np.eye(4))
        r = m[:3, :3]
        t = m[:3, 3]
        try:
            rinv_t = np.linalg.inv(r).T
        except np.linalg.LinAlgError:
            rinv_t = r
        for pr in doc["meshes"][n["mesh"]].get("primitives", []):
            if keep_materials is not None:
                mi = pr.get("material")
                name = mats[mi].get("name", "") if mi is not None and mi < len(mats) else ""
                if name not in keep_materials:
                    continue
            if pr.get("mode", 4) != 4:
                raise SystemExit(f"mode de primitive non géré : {pr.get('mode')}")
            attrs: dict[str, np.ndarray] = {}
            meta: dict[str, tuple] = {}
            for k, ai in pr["attributes"].items():
                a = doc["accessors"][ai]
                raw = accessor_array(doc, bin_, ai)
                if k == "POSITION":
                    arr = (raw.astype(np.float64) @ r.T + t).astype(np.float32)
                    meta[k] = (5126, "VEC3", False)
                elif k == "NORMAL":
                    arr = raw.astype(np.float64) @ rinv_t.T
                    ln = np.linalg.norm(arr, axis=1, keepdims=True)
                    arr = (arr / np.maximum(ln, 1e-9)).astype(np.float32)
                    meta[k] = (5126, "VEC3", False)
                else:
                    arr = raw.copy()
                    meta[k] = (a["componentType"], a["type"], bool(a.get("normalized", False)))
                attrs[k] = arr
            pos = attrs["POSITION"]
            if "indices" in pr:
                idx = accessor_array(doc, bin_, pr["indices"]).astype(np.int64).reshape(-1, 3)
            else:
                idx = np.arange(len(pos), dtype=np.int64).reshape(-1, 3)
            if len(idx) == 0:
                continue
            tri = pos[idx]
            cen = tri[:, :, [0, 2]].astype(np.float64).mean(axis=1)
            prims.append(_Prim(ni, str(n.get("name", f"node{ni}")), pr, attrs, meta, idx, cen))
    return prims


def _texture_indices(obj, out: set[int]) -> None:
    if isinstance(obj, dict):
        if "index" in obj and isinstance(obj["index"], int):
            keys = set(obj.keys())
            if keys <= {"index", "texCoord", "scale", "strength", "extensions", "extras"}:
                out.add(obj["index"])
        for v in obj.values():
            _texture_indices(v, out)
    elif isinstance(obj, list):
        for v in obj:
            _texture_indices(v, out)


def _material_info(doc: dict, bin_: bytes) -> list[dict]:
    """Pour chaque matériau source : images, textures, samplers utilisés et octets."""
    info: list[dict] = []
    textures = doc.get("textures", [])
    images = doc.get("images", [])
    bvs = doc.get("bufferViews", [])
    for mat in doc.get("materials", []):
        texs: set[int] = set()
        _texture_indices(mat, texs)
        texs = {t for t in texs if 0 <= t < len(textures)}
        imgs: set[int] = set()
        samps: set[int] = set()
        for t in texs:
            tx = textures[t]
            if isinstance(tx.get("source"), int):
                imgs.add(tx["source"])
            if isinstance(tx.get("sampler"), int):
                samps.add(tx["sampler"])
        nbytes = 0
        for im in imgs:
            if im >= len(images):
                continue
            img = images[im]
            if "bufferView" in img:
                nbytes += bvs[img["bufferView"]]["byteLength"]
            elif "uri" in img:
                nbytes += len(img["uri"])
        info.append(
            {
                "texs": texs,
                "imgs": imgs,
                "samps": samps,
                "img_bytes": nbytes,
                "json": len(json.dumps(mat, separators=(",", ":"))),
            }
        )
    return info


def _estimate_bytes(prims: list[_Prim], masks: list[np.ndarray], mat_info: list[dict], index_u32: bool) -> int:
    total = 2000  # scène, nœuds, buffers, accesseurs (approx.)
    used_mats: set[int] = set()
    for p, mask in zip(prims, masks):
        tris = p.indices[mask]
        if len(tris) == 0:
            continue
        if p.material is not None:
            used_mats.add(p.material)
        uniq = np.unique(tris.ravel())
        vbytes = 0
        for k, arr in p.attrs.items():
            _, ty, _ = p.meta[k]
            vbytes += arr.dtype.itemsize * CTYPE[ty]
        total += len(uniq) * vbytes + len(tris) * 3 * (4 if index_u32 else 2)
        total += 220  # accesseurs / tampons / primitive
    img_bytes = 0
    img_count = 0
    for m in used_mats:
        if m < len(mat_info):
            img_bytes += mat_info[m]["img_bytes"]
            img_count += len(mat_info[m]["imgs"])
            total += mat_info[m]["json"] + 180
    total += img_bytes + img_count * 120
    return total + 400 * len(used_mats)


class _Masks:
    """Masques par primitive, stockés en plages d'indices triés (compact)."""

    def __init__(self, ranges: list[tuple[int, int, int]]):
        self.ranges = ranges

    def to_masks(self, lens: list[int]) -> list[np.ndarray]:
        out = [np.zeros(l, dtype=bool) for l in lens]
        for pi, a, b in self.ranges:
            out[pi][a:b] = True
        return out


def _ranges_from_idx(pi: int, idx: np.ndarray) -> list[tuple[int, int, int]]:
    if len(idx) == 0:
        return []
    breaks = np.flatnonzero(np.diff(idx) != 1)
    out = []
    start = 0
    for b in breaks:
        out.append((pi, int(idx[start]), int(idx[b]) + 1))
        start = b + 1
    out.append((pi, int(idx[start]), int(idx[-1]) + 1))
    return out


def _new_doc(doc: dict, bin_: bytes, used_mats: list[int], mat_info: list[dict]) -> tuple[dict, bytearray, dict[int, int]]:
    out: dict = {"asset": copy.deepcopy(doc.get("asset", {"version": "2.0"}))}
    for k in ("extensionsUsed", "extensionsRequired"):
        if k in doc:
            out[k] = copy.deepcopy(doc[k])
    out_bin = bytearray()
    out["accessors"] = []
    out["bufferViews"] = []
    out["materials"] = []
    out["textures"] = []
    out["samplers"] = []
    out["images"] = []
    mat_map: dict[int, int] = {}
    tex_map: dict[int, int] = {}
    img_map: dict[int, int] = {}
    samp_map: dict[int, int] = {}
    src_tex = doc.get("textures", [])
    src_img = doc.get("images", [])
    src_samp = doc.get("samplers", [])
    for mi in used_mats:
        mat = copy.deepcopy(doc["materials"][mi])
        inf = mat_info[mi] if mi < len(mat_info) else {"texs": set(), "imgs": set(), "samps": set()}

        def remap_tex(obj):
            if isinstance(obj, dict):
                if "index" in obj and isinstance(obj["index"], int) and obj["index"] in inf["texs"]:
                    ti = obj["index"]
                    if ti not in tex_map:
                        tx = copy.deepcopy(src_tex[ti])
                        if isinstance(tx.get("source"), int):
                            im = tx["source"]
                            if im not in img_map:
                                img = copy.deepcopy(src_img[im])
                                if "bufferView" in img:
                                    bv = doc["bufferViews"][img["bufferView"]]
                                    start = bv.get("byteOffset", 0)
                                    data = bin_[start : start + bv["byteLength"]]
                                    while len(out_bin) % 4:
                                        out_bin.append(0)
                                    out["bufferViews"].append({"buffer": 0, "byteOffset": len(out_bin), "byteLength": len(data)})
                                    out_bin.extend(data)
                                    img["bufferView"] = len(out["bufferViews"]) - 1
                                img_map[im] = len(out["images"])
                                out["images"].append(img)
                            tx["source"] = img_map[im]
                        if isinstance(tx.get("sampler"), int):
                            sm = tx["sampler"]
                            if sm not in samp_map:
                                samp_map[sm] = len(out["samplers"])
                                out["samplers"].append(copy.deepcopy(src_samp[sm]))
                            tx["sampler"] = samp_map[sm]
                        tex_map[ti] = len(out["textures"])
                        out["textures"].append(tx)
                    obj["index"] = tex_map[ti]
                for v in obj.values():
                    remap_tex(v)
            elif isinstance(obj, list):
                for v in obj:
                    remap_tex(v)

        remap_tex(mat)
        mat_map[mi] = len(out["materials"])
        out["materials"].append(mat)
    for k in ("textures", "samplers", "images"):
        if not out[k]:
            del out[k]
    return out, out_bin, mat_map


def _add_accessor(out_doc: dict, out_bin: bytearray, arr: np.ndarray, ctype: int, ty: str, indexed: bool = False, normalized: bool = False, minmax: bool = False) -> int:
    arr = np.ascontiguousarray(arr)
    while len(out_bin) % 4:
        out_bin.append(0)
    start = len(out_bin)
    out_bin.extend(arr.tobytes())
    bv = {"buffer": 0, "byteOffset": start, "byteLength": arr.nbytes}
    if indexed:
        bv["target"] = 34963
    out_doc["bufferViews"].append(bv)
    acc = {"bufferView": len(out_doc["bufferViews"]) - 1, "componentType": ctype, "count": int(arr.shape[0]), "type": ty}
    if normalized:
        acc["normalized"] = True
    if minmax:
        a2 = arr.reshape(arr.shape[0], -1)
        acc["min"] = [float(v) for v in a2.min(axis=0)]
        acc["max"] = [float(v) for v in a2.max(axis=0)]
    out_doc["accessors"].append(acc)
    return len(out_doc["accessors"]) - 1


def _write_chunk(doc: dict, bin_: bytes, prims: list[_Prim], masks: list[np.ndarray], mat_info: list[dict], path: Path, scene_name: str):
    used_mats = sorted({prims[pi].material for pi, m in enumerate(masks) if m.any() and prims[pi].material is not None})
    out_doc, out_bin, mat_map = _new_doc(doc, bin_, used_mats, mat_info)
    nodes_out = []
    meshes_out = []
    mn = np.full(3, np.inf)
    mx = np.full(3, -np.inf)
    tris_total = 0
    by_node: dict[int, list[int]] = {}
    for pi, m in enumerate(masks):
        if m.any():
            by_node.setdefault(prims[pi].node_key, []).append(pi)
    for nk, pis in by_node.items():
        prims_out = []
        node_name = prims[pis[0]].node_name
        for pi in pis:
            p = prims[pi]
            sel = p.indices[masks[pi]]
            tris_total += len(sel)
            uniq, inverse = np.unique(sel.ravel(), return_inverse=True)
            new_idx = inverse.reshape(-1, 3).astype(np.uint32)
            use_u32 = p.force_u32 or uniq.size > 65534
            idx_arr = new_idx if use_u32 else new_idx.astype(np.uint16)
            attributes = {}
            for k in p.attrs:
                arr = p.attrs[k][uniq]
                if k == "POSITION":
                    mn = np.minimum(mn, arr.min(axis=0).astype(np.float64))
                    mx = np.maximum(mx, arr.max(axis=0).astype(np.float64))
                ctype, ty, norm = p.meta[k]
                if k == "POSITION":
                    attributes[k] = _add_accessor(out_doc, out_bin, arr.astype(np.float32), ctype, ty, normalized=False, minmax=True)
                else:
                    attributes[k] = _add_accessor(out_doc, out_bin, arr, ctype, ty, normalized=norm)
            npr = {"attributes": attributes}
            npr["indices"] = _add_accessor(out_doc, out_bin, idx_arr.reshape(-1), 5125 if use_u32 else 5123, "SCALAR", indexed=True)
            if p.material is not None:
                npr["material"] = mat_map[p.material]
            npr["mode"] = 4
            prims_out.append(npr)
        mesh = {"name": node_name, "primitives": prims_out}
        meshes_out.append(mesh)
        nodes_out.append({"name": node_name, "mesh": len(meshes_out) - 1})
    out_doc["nodes"] = nodes_out
    out_doc["meshes"] = meshes_out
    out_doc["scenes"] = [{"name": scene_name, "nodes": list(range(len(nodes_out)))}]
    out_doc["scene"] = 0
    write_glb(path, out_doc, bytes(out_bin))
    return {
        "tris": tris_total,
        "min": [round(float(v), 3) for v in mn],
        "max": [round(float(v), 3) for v in mx],
    }


def split_glb(
    src: Path,
    out_dir: Path,
    stem: str,
    max_bytes: int = DEFAULT_MAX_BYTES,
    keep_materials: set[str] | None = None,
) -> list[dict]:
    doc, bin_ = read_glb(src)
    prims = _collect_prims(doc, bin_, keep_materials=keep_materials)
    if not prims:
        raise SystemExit(f"aucune primitive : {src}")
    mat_info = _material_info(doc, bin_)
    lens = [len(p.indices) for p in prims]
    all_ranges = _ranges_from_idx(0, np.zeros(0, dtype=np.int64))
    for pi, l in enumerate(lens):
        all_ranges.append((pi, 0, l))
    leaves: list[list[tuple[int, int, int]]] = []

    def rec(ranges: list[tuple[int, int, int]], depth: int) -> None:
        masks = _Masks(ranges).to_masks(lens)
        tris = sum(int(m.sum()) for m in masks)
        if tris == 0:
            return
        est = _estimate_bytes(prims, masks, mat_info, False)
        if est > max_bytes:
            est32 = _estimate_bytes(prims, masks, mat_info, True)
            if est32 > est:
                est = est32
        if est <= max_bytes or depth > 12 or tris < 64:
            leaves.append(ranges)
            return
        xs = np.concatenate([p.centroids[m][:, 0] for p, m in zip(prims, masks) if m.any()])
        zs = np.concatenate([p.centroids[m][:, 1] for p, m in zip(prims, masks) if m.any()])
        axis = 0 if (xs.max() - xs.min()) >= (zs.max() - zs.min()) else 1
        vals = xs if axis == 0 else zs
        cut = float(np.median(vals))
        for attempt in range(4):
            left: list[tuple[int, int, int]] = []
            right: list[tuple[int, int, int]] = []
            for pi, m in enumerate(masks):
                if not m.any():
                    continue
                idx = np.flatnonzero(m)
                side = prims[pi].centroids[idx, axis] <= cut
                if side.any():
                    left.extend(_ranges_from_idx(pi, idx[np.flatnonzero(side)]))
                if (~side).any():
                    right.extend(_ranges_from_idx(pi, idx[np.flatnonzero(~side)]))
            if left and right:
                rec(left, depth + 1)
                rec(right, depth + 1)
                return
            # Tous les triangles au même endroit sur cet axe : essayer l'autre.
            axis = 1 - axis
            vals = xs if axis == 0 else zs
            cut = float(np.median(vals))
        leaves.append(ranges)

    rec(all_ranges, 0)
    chunks: list[dict] = []
    out_dir.mkdir(parents=True, exist_ok=True)
    for ci, ranges in enumerate(leaves):
        masks = _Masks(ranges).to_masks(lens)
        path = out_dir / f"{stem}_p{ci:02d}.glb"
        stat = _write_chunk(doc, bin_, prims, masks, mat_info, path, f"{stem} {ci}")
        chunks.append({"file": path, "part": ci, "parts": len(leaves), "size": path.stat().st_size, **stat})
    return chunks


def carve_glb(src: Path, dst: Path, xmin: float, zmin: float, xmax: float, zmax: float) -> int:
    """Retire d'un GLB les triangles dont le centroïde tombe dans un rectangle x,z local.

    Les transformations des nœuds sont cuites. Retourne le nombre de triangles retirés.
    """
    doc, bin_ = read_glb(src)
    prims = _collect_prims(doc, bin_)
    mat_info = _material_info(doc, bin_)
    masks: list[np.ndarray] = []
    removed = 0
    for p in prims:
        pos = p.attrs["POSITION"]
        tri = pos[p.indices]  # (ntri, 3, 3)
        ax0 = tri[:, :, 0].min(axis=1)
        ax1 = tri[:, :, 0].max(axis=1)
        az0 = tri[:, :, 2].min(axis=1)
        az1 = tri[:, :, 2].max(axis=1)
        inside = (ax1 >= xmin) & (ax0 <= xmax) & (az1 >= zmin) & (az0 <= zmax)
        removed += int(inside.sum())
        masks.append(~inside)
    _write_chunk(doc, bin_, prims, masks, mat_info, dst, src.stem)
    return removed


if __name__ == "__main__":
    args = sys.argv[1:]
    if len(args) < 3:
        raise SystemExit("usage : glb_split.py SRC.glb OUT_DIR STEM [--max-mb 7.5]")
    src = Path(args[0])
    out_dir = Path(args[1])
    stem = args[2]
    max_mb = 7.5
    if "--max-mb" in args:
        max_mb = float(args[args.index("--max-mb") + 1])
    chunks = split_glb(src, out_dir, stem, int(max_mb * MIB))
    for c in chunks:
        print(f"{c['size']/MIB:6.2f} MiB {c['tris']:7d} tris  {c['file'].name}  min {c['min']} max {c['max']}")
