"""Importe des modeles GLB de la maquette « town » (ChatGPT) dans mopila.

Sources : C:/Users/LeloEduk/Documents/ChatGPT/town
  - PN_VEHICULES_V4/Nzoko.glb -> assets/models/bus_nzoko.glb
  - PN_VEHICULES_V4/Ocean.glb -> assets/models/bus_ocean.glb

Les GLB V4 sont en metres, Y haut, mais le car regarde -X. make_buses.py
exporte ses cars nez vers +Z (convention attendue par GlbModels.front()).
On ajoute donc une racine tournee de +90 deg autour de Y (quaternion
glTF x, y, z, w = 0, sin45, 0, cos45), sans toucher aux buffers.

Usage : python tool/import_town.py [chemin_vers_town]
"""
import json
import os
import shutil
import struct
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
TOWN = sys.argv[1] if len(sys.argv) > 1 else r'C:\Users\LeloEduk\Documents\ChatGPT\town'
OUT = os.path.join(ROOT, 'assets', 'models')

JOBS = [
    ('PN_VEHICULES_V4/Nzoko.glb', 'bus_nzoko.glb'),
    ('PN_VEHICULES_V4/Ocean.glb', 'bus_ocean.glb'),
]

SIN45 = 0.7071067811865476


def turn_to_plus_z(glb: bytes) -> bytes:
    """Ajoute une racine tournee de +90 deg autour de Y (-X -> +Z)."""
    magic, version, total = struct.unpack('<4sII', glb[:12])
    assert magic == b'glTF' and version == 2, 'GLB 2 attendu'
    jlen, jtype = struct.unpack('<II', glb[12:20])
    assert jtype == 0x4E4F534A, 'chunk JSON attendu'
    doc = json.loads(glb[20:20 + jlen])
    rest = glb[20 + jlen:]

    roots = doc['scenes'][doc.get('scene', 0)]['nodes']
    node = {
        'name': 'Racine',
        'rotation': [0.0, SIN45, 0.0, SIN45],
        'children': list(roots),
    }
    doc['nodes'].append(node)
    doc['scenes'][doc.get('scene', 0)]['nodes'] = [len(doc['nodes']) - 1]

    # Le chunk JSON doit etre multiple de 4 (espaces), le BIN reste tel quel.
    blob = json.dumps(doc, separators=(',', ':'), ensure_ascii=False).encode('utf-8')
    blob += b' ' * (-len(blob) % 4)
    body = struct.pack('<II', len(blob), 0x4E4F534A) + blob + rest
    return struct.pack('<4sII', b'glTF', 2, 12 + len(body)) + body


def stats(glb: bytes):
    jlen, = struct.unpack('<I', glb[12:16])
    doc = json.loads(glb[20:20 + jlen])
    tris = sum(doc['accessors'][p['indices']]['count'] // 3
               for m in doc.get('meshes', []) for p in m['primitives'] if 'indices' in p)
    return len(doc.get('meshes', [])), tris


def main():
    for rel, name in JOBS:
        src = os.path.join(TOWN, rel)
        dst = os.path.join(OUT, name)
        if not os.path.isfile(src):
            print('absent :', src)
            continue
        with open(src, 'rb') as f:
            raw = f.read()
        turned = turn_to_plus_z(raw)
        with open(dst, 'wb') as f:
            f.write(turned)
        meshes, tris = stats(turned)
        print('%-16s <- %-28s %5.2f Mo  %3d maillages  %d triangles' % (
            name, rel.split('/')[-1], len(turned) / 1048576, meshes, tris))


if __name__ == '__main__':
    main()
