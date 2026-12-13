"""Voiture d'auto-école Mopila : berline 4 portes, carrosserie lissée.

Exporte assets/models/voiture_auto_ecole.glb. La caisse seule : les roues, les feux et le
panneau « AUTO-ÉCOLE » sont ajoutés par le jeu (roues qui tournent, feux qui s'allument).
Couleurs repères lues par le jeu :
  - carrosserie blanc pur (1, 1, 1) : repeinte à la couleur choisie dans le garage ;
  - vitres très lisses (rugosité 0.04) : remplacées par le verre teinté transparent.

Repère : avant vers -Y (devient +Z dans le jeu), mètres, roues au sol.
Empattement 2.8 m (roues à y = ±1.4), voie 1.72 m, longueur 4.5 m, comme CarModel.

blender --background --factory-startup --python tool/blender/make_school_car.py -- [aperçu.png]
"""
import math
import os
import sys

import bpy

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import kit  # noqa: E402

for o in list(bpy.data.objects):
    bpy.data.objects.remove(o)

paint = kit.material("carrosserie", (1, 1, 1), rough=0.35, metal=0.3)
glass = kit.material("vitres", (0.03, 0.045, 0.06), rough=0.04, metal=0.1)
black = kit.material("plastique_noir", (0.035, 0.035, 0.04), rough=0.6)
chrome = kit.material("chrome", (0.75, 0.76, 0.78), rough=0.2, metal=1.0)
plate = kit.material("plaque", (0.92, 0.92, 0.86), rough=0.5)
MATS = [paint, glass, black, chrome, plate]
P, G, K, C, PL = range(5)

L2 = 2.25           # demi-longueur
WHEEL_Y = 1.4
ARCH_R = 0.47       # rayon des passages de roue (roue 0.36)


def lerp_profile(pts, y):
    for (y0, z0), (y1, z1) in zip(pts, pts[1:]):
        if y0 <= y <= y1:
            t = (y - y0) / (y1 - y0) if y1 > y0 else 0
            t = t * t * (3 - 2 * t)  # lissé
            return z0 + (z1 - z0) * t
    return pts[-1][1]


# Profil du dessus (avant à -Y) : capot, pare-brise, pavillon, lunette, coffre.
TOP = [(-L2, 0.66), (-2.17, 0.8), (-1.95, 0.88), (-1.2, 0.96), (-0.78, 0.99), (-0.12, 1.42),
       (0.95, 1.43), (1.5, 1.07), (2.08, 1.04), (2.2, 0.94), (L2, 0.66)]
WS = (-0.78, -0.12)     # pare-brise (y)
RW = (0.95, 1.5)        # lunette arrière


def top(y):
    return lerp_profile(TOP, y)


def half_width(y):
    t = abs(y) / L2
    return 0.9 - 0.09 * t ** 6


def bottom(y):
    """Bas de caisse, relevé en arc au-dessus des roues."""
    z = 0.3
    for wy in (-WHEEL_Y, WHEEL_Y):
        d = abs(y - wy)
        if d < ARCH_R:
            z = max(z, 0.36 + math.sqrt(ARCH_R * ARCH_R - d * d))
    if abs(y) > L2 - 0.15:
        z = max(z, 0.3 + (abs(y) - (L2 - 0.15)) * 0.8)
    return z


def in_cabin(y):
    return WS[0] <= y <= RW[1]


def section(y):
    """Demi-section (x >= 0) de bas en haut, 9 points, puis le centre du toit."""
    w = half_width(y)
    zt = top(y)
    zb = bottom(y)
    belt = min(0.93, zt - 0.03)
    gw_low = w - 0.05
    gw_top = w - 0.24 if in_cabin(y) else w - 0.12
    # Greenhouse : de la ceinture au toit (s'écrase sur le capot/coffre).
    cab_h = max(0.0, zt - belt)
    return [
        (w - 0.08, zb),
        (w, zb + 0.1),
        (w + 0.01, 0.62),
        (w, belt - 0.06),
        (w - 0.03, belt),
        (gw_low, belt + cab_h * 0.08),
        (gw_top + 0.06, belt + cab_h * 0.86),
        (gw_top, zt - 0.015),
        (gw_top * 0.5, zt),
        (0.0, zt + 0.005),
    ]


N = 60
ys = [-L2 + 2 * L2 * i / N for i in range(N + 1)]
B = kit.Builder()
rings = []
for y in ys:
    sec = section(y)
    # De bas-gauche à bas-droit en passant par le toit.
    full = [(-x, z) for x, z in sec[:-1]] + [sec[-1]] + [(x, z) for x, z in reversed(sec[:-1])]
    rings.append([B.vert((x, y, z)) for x, z in full])

M = len(rings[0])
mid = M // 2


def strip_mat(k, y0, y1):
    """Matériau de la bande k (entre les points k et k+1 de la section complète)."""
    ym = (y0 + y1) / 2
    j = k if k < mid else M - 2 - k          # indice côté gauche, symétrique
    if j in (5,):                             # vitres latérales
        if WS[0] + 0.12 < ym < RW[0] + 0.15 and not (0.33 < ym < 0.43) and not (-0.12 < ym < -0.04):
            return G
        return P
    if j in (6, 7, 8):                        # pavillon, pare-brise et lunette
        if WS[0] + 0.02 < ym < WS[1] - 0.02 or RW[0] + 0.03 < ym < RW[1] - 0.03:
            return G
        return P
    return P


for i in range(N):
    a, b = rings[i], rings[i + 1]
    for k in range(M - 1):
        m = strip_mat(k, ys[i], ys[i + 1])
        B.face((a[k], a[k + 1], b[k + 1], b[k]), ((0, 0), (1, 0), (1, 1), (0, 1)), m)
# Dessous.
for i in range(N):
    a, b = rings[i], rings[i + 1]
    B.face((a[0], b[0], b[-1], a[-1]), ((0, 0), (1, 0), (1, 1), (0, 1)), K)
body = B.build("carrosserie", MATS, smooth=True)

# Faces avant et arrière, à part et sans lissage (sinon l'ombrage file).
E = kit.Builder()
for ring, rev in ((rings[0], False), (rings[-1], True)):
    pts = [B.v[p] for p in ring]
    y = pts[0][1]
    zc = sum(p[2] for p in pts) / len(pts)
    idx = [E.vert(p) for p in pts]
    c = E.vert((0, y, zc))
    for k in range(len(idx) - 1):
        tri = (idx[k], idx[k + 1], c)
        E.face(tri[::-1] if not rev else tri, ((0, 0), (1, 0), (0.5, 1)), P)
caps = E.build("faces", MATS)
mod = body.modifiers.new("lisse", "EDGE_SPLIT")
mod.split_angle = math.radians(40)

# Détails : pare-chocs, calandre, plaques, rétroviseurs, poignées, bas de caisse.
D = kit.Builder()
kit.box(D, 0, -L2 + 0.01, 0.3, 1.66, 0.1, 0.15, K)            # pare-choc avant
kit.box(D, 0, L2 - 0.01, 0.32, 1.66, 0.1, 0.15, K)            # pare-choc arrière
kit.box(D, 0, -L2 - 0.005, 0.56, 0.82, 0.04, 0.14, K)         # calandre
kit.box(D, 0, -L2 - 0.006, 0.6, 0.86, 0.035, 0.018, C)        # jonc chromé
kit.box(D, 0, -L2 - 0.045, 0.31, 0.5, 0.02, 0.11, PL)           # plaque avant
kit.box(D, 0, L2 + 0.045, 0.48, 0.5, 0.02, 0.11, PL)           # plaque arrière
for s in (-1, 1):
    kit.box(D, s * 0.99, -0.62, 0.92, 0.16, 0.08, 0.1, P)     # rétroviseurs
    kit.box(D, s * 0.93, -0.64, 0.95, 0.06, 0.05, 0.04, K)
    for y in (-0.35, 0.55):                                   # poignées de porte
        kit.box(D, s * 0.915, y, 0.83, 0.02, 0.16, 0.035, C)
    kit.box(D, s * 0.9, 0, 0.27, 0.05, 1.9, 0.08, K)          # bas de caisse
    # baguettes de protection latérales
    kit.box(D, s * 0.915, 0, 0.5, 0.02, 1.7, 0.05, K)
details = D.build("details", MATS)

kit.export([body, caps, details], "voiture_auto_ecole.glb", tag="vehicles")

if len(sys.argv) > sys.argv.index("--") + 1 if "--" in sys.argv else False:
    out = sys.argv[sys.argv.index("--") + 1]
    paint.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.9, 0.9, 0.88, 1)
    W = kit.Builder()
    tyre = kit.material("pneu", (0.03, 0.03, 0.03), rough=0.9)
    for x in (-0.86, 0.86):
        for y in (-WHEEL_Y, WHEEL_Y):
            kit.wheel(W, x, y, 0.36, 0.24, 0, 1, sides=20)
    wheels = W.build("roues", [tyre, chrome])
    kit.render_preview(out, [(body, (0, 0, 0)), (caps, (0, 0, 0)), (details, (0, 0, 0)), (wheels, (0, 0, 0))],
                       (5.2, -5.6, 2.4), (0, 0, 0.6), size=(1200, 700), lens=40)
