"""Réduit les textures des gros modèles GLB pour un chargement web rapide.

flutter_scene convertit chaque GLB en .fsceneb avec des textures non compressées :
trois textures 2048x2048 donnent 10 à 15 Mo par modèle, trop lourd sur un réseau
mobile. Ici on réduit chaque image à une taille maximale (la gare, vue de près, garde
1024 ; les véhicules du trafic passent à 512). Le fichier d'origine est gardé dans
tool/models_src/ la première fois, et c'est toujours lui qui sert de source.

Usage : python tool/shrink_textures.py
"""
import io
import os
import shutil
import sys

from PIL import Image

sys.path.insert(0, os.path.dirname(__file__))
from recolor_taxi import read_glb, write_glb  # noqa: E402

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
MODELS = os.path.join(ROOT, "assets", "models")
SRC = os.path.join(ROOT, "tool", "models_src")

# Modèle -> taille maximale des textures.
TARGETS = {
    "gare_cfco": 1024,
    "taxi_berline_pointe_noire": 512,
    "foula_foula_pointe_noire": 512,
}


def shrink(name, size):
    glb = os.path.join(MODELS, name + ".glb")
    # Le taxi repeint a déjà son original (avant peinture) dans models_src :
    # on repart du GLB repeint, sauvegardé à part.
    orig = os.path.join(SRC, name + ".full.glb")
    if not os.path.exists(orig):
        shutil.copy(glb, orig)
    js, binc = read_glb(orig)
    image_views = {im["bufferView"]: i for i, im in enumerate(js.get("images", [])) if "bufferView" in im}
    out, views = bytearray(), []
    for vi, v in enumerate(js["bufferViews"]):
        start = v.get("byteOffset", 0)
        blob = binc[start: start + v["byteLength"]]
        if vi in image_views:
            im = js["images"][image_views[vi]]
            pic = Image.open(io.BytesIO(blob))
            if max(pic.size) > size:
                pic = pic.resize((size, size * pic.size[1] // pic.size[0]), Image.LANCZOS)
                buf = io.BytesIO()
                if im.get("mimeType") == "image/jpeg":
                    pic.convert("RGB").save(buf, "JPEG", quality=88)
                else:
                    pic.save(buf, "PNG", optimize=True)
                blob = buf.getvalue()
        while len(out) % 4:
            out += b"\0"
        nv = dict(v)
        nv["byteOffset"] = len(out)
        nv["byteLength"] = len(blob)
        out += blob
        views.append(nv)
    js["bufferViews"] = views
    js["buffers"][0]["byteLength"] = len(out)
    write_glb(glb, js, bytes(out))
    print(f"{name}: {os.path.getsize(orig) // 1024} Ko -> {os.path.getsize(glb) // 1024} Ko (textures {size})")


if __name__ == "__main__":
    for n, s in TARGETS.items():
        shrink(n, s)
