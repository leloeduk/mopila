"""Repeint le taxi de Pointe-Noire en bleu foncé avec de petites parties blanches.

Le modèle assets/models/taxi_berline_pointe_noire.glb porte une texture de couleur : les
pixels bleu clair (carrosserie) passent en bleu foncé en gardant leur ombrage ; le blanc,
le noir et les vitres ne changent pas. Le fichier d'origine est gardé dans tool/models_src/
la première fois.

Usage : python tool/recolor_taxi.py [--dump DOSSIER]
"""
import colorsys
import io
import json
import os
import shutil
import struct
import sys

from PIL import Image

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
GLB = os.path.join(ROOT, "assets", "models", "taxi_berline_pointe_noire.glb")
ORIG = os.path.join(ROOT, "tool", "models_src", "taxi_berline_pointe_noire.orig.glb")


def read_glb(path):
    data = open(path, "rb").read()
    magic, version, length = struct.unpack_from("<III", data, 0)
    assert magic == 0x46546C67
    off = 12
    js, binc = None, None
    while off < length:
        clen, ctype = struct.unpack_from("<II", data, off)
        chunk = data[off + 8: off + 8 + clen]
        if ctype == 0x4E4F534A:
            js = json.loads(chunk)
        elif ctype == 0x004E4942:
            binc = chunk
        off += 8 + clen
    return js, binc


def write_glb(path, js, binc):
    jb = json.dumps(js, separators=(",", ":")).encode()
    jb += b" " * ((4 - len(jb) % 4) % 4)
    binc += b"\0" * ((4 - len(binc) % 4) % 4)
    total = 12 + 8 + len(jb) + 8 + len(binc)
    with open(path, "wb") as f:
        f.write(struct.pack("<III", 0x46546C67, 2, total))
        f.write(struct.pack("<II", len(jb), 0x4E4F534A) + jb)
        f.write(struct.pack("<II", len(binc), 0x004E4942) + binc)


def recolor(img):
    img = img.convert("RGBA")
    px = img.load()
    w, h = img.size
    changed = 0
    for y in range(h):
        for x in range(w):
            r, g, b, a = px[x, y]
            hh, s, v = colorsys.rgb_to_hsv(r / 255, g / 255, b / 255)
            # Bleu de la carrosserie (clair ou moyen), pas le blanc ni les vitres sombres.
            if 0.5 < hh < 0.7 and s > 0.22 and v > 0.3:
                nr, ng, nb = colorsys.hsv_to_rgb(0.615, min(1.0, 0.55 + s * 0.4), 0.22 + v * 0.32)
                px[x, y] = (int(nr * 255), int(ng * 255), int(nb * 255), a)
                changed += 1
    return img, changed / (w * h)


def main():
    dump = sys.argv[sys.argv.index("--dump") + 1] if "--dump" in sys.argv else None
    if not os.path.exists(ORIG):
        shutil.copy(GLB, ORIG)
    js, binc = read_glb(ORIG)
    views = js["bufferViews"]
    # Reconstruit le buffer binaire vue par vue, en remplaçant les images.
    out = bytearray()
    new_views = []
    # Seules les textures de couleur (pas les normales ni la rugosité).
    color_tex = {m["pbrMetallicRoughness"]["baseColorTexture"]["index"]
                 for m in js.get("materials", []) if "baseColorTexture" in m.get("pbrMetallicRoughness", {})}
    color_img = {js["textures"][t]["source"] for t in color_tex}
    image_views = {im["bufferView"]: i for i, im in enumerate(js.get("images", []))
                   if "bufferView" in im and i in color_img}
    for vi, v in enumerate(views):
        start = v.get("byteOffset", 0)
        blob = binc[start: start + v["byteLength"]]
        if vi in image_views:
            im = js["images"][image_views[vi]]
            pic = Image.open(io.BytesIO(blob))
            if dump:
                os.makedirs(dump, exist_ok=True)
                pic.save(os.path.join(dump, f"image{image_views[vi]}_avant.png"))
            new, frac = recolor(pic)
            print(f"image {image_views[vi]} {pic.size} {im.get('mimeType')}: {frac:.0%} repeint")
            buf = io.BytesIO()
            if im.get("mimeType") == "image/jpeg":
                new.convert("RGB").save(buf, "JPEG", quality=90)
            else:
                new.save(buf, "PNG", optimize=True)
            blob = buf.getvalue()
            if dump:
                new.save(os.path.join(dump, f"image{image_views[vi]}_apres.png"))
        while len(out) % 4:
            out += b"\0"
        nv = dict(v)
        nv["byteOffset"] = len(out)
        nv["byteLength"] = len(blob)
        out += blob
        new_views.append(nv)
    js["bufferViews"] = new_views
    js["buffers"][0]["byteLength"] = len(out)
    write_glb(GLB, js, bytes(out))
    print("écrit", GLB, os.path.getsize(GLB) // 1024, "Ko")


if __name__ == "__main__":
    main()
