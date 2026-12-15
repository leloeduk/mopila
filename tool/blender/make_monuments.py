"""Monuments de Pointe-Noire faits dans Blender d'après les photos du centre-ville.

Bâtiments (façade vers -Y dans Blender = +Z dans le jeu, centrés, pied à z = 0) :
  - assets/models/hotel_balcons.glb     grand hôtel blanc à balcons filants arrondis, tour grise
                                         à losanges (bord de mer)
  - assets/models/immeuble_turquoise.glb bureaux en mur-rideau turquoise, couronne blanche et
                                         lanterne octogonale vitrée
  - assets/models/mairie.glb            hôtel de ville blanc : arcades au rez-de-chaussée,
                                         balcons à garde-corps, liserés bleus, drapeaux
Train (avant vers -Y = +Z dans le jeu, sur les rails) :
  - assets/models/train_cfco.glb        locomotive diesel et trois wagons couverts bruns

Usage (depuis la racine du projet) :
  blender --background --factory-startup --python tool/blender/make_monuments.py [-- APERCU.png]

Création originale du projet Mopila : aucune marque ni logo réel.
"""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bpy, math
from kit import BUILD, Builder, box, disc_cyl, export, image, material, prism, recenter, rect, render_preview, tube, wheel

argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
only = next((a[5:] for a in argv if a.startswith("only:")), None)
preview_args = [a for a in argv if not a.startswith("only:")]
bpy.ops.wm.read_factory_settings(use_empty=True)
DIMS = {}


def done(B, name, mats, file):
    ob = B.build(name, mats)
    DIMS[file] = recenter(ob)
    if only is None or file == only:
        export([ob], file, "monuments")
    return ob


# ================================================================== textures
def balcony_fill(u, v):
    """Un étage d'hôtel (v de bas en haut) : baie vitrée claire derrière le balcon."""
    if v < 0.12 or v > 0.9:
        return (0.9, 0.9, 0.88, 1)
    if (u * 3) % 1 < 0.04:
        return (0.75, 0.76, 0.76, 1)
    k = 0.55 + 0.35 * v
    return (0.55 * k, 0.68 * k, 0.72 * k, 1)


def diamond_fill(u, v):
    """Tour grise à grands losanges noirs, comme sur la façade de l'hôtel."""
    d = abs((u * 1) % 1 - 0.5) + abs((v * 1) % 1 - 0.5)
    if 0.17 < d < 0.27:
        return (0.12, 0.12, 0.13, 1)
    if d < 0.08:
        return (0.12, 0.12, 0.13, 1)
    return (0.74, 0.74, 0.72, 1)


def curtain_fill(u, v):
    """Mur-rideau turquoise : grands panneaux, joints clairs, reflet du ciel en haut."""
    if (u * 2) % 1 < 0.025 or v < 0.03:
        return (0.78, 0.86, 0.86, 1)
    k = 0.8 + 0.3 * v
    return (0.16 * k, 0.6 * k, 0.66 * k, 1)


def mairie_fill(u, v):
    """Étage de la mairie : mur blanc, porte-fenêtre à volets bleus, liseré bleu en haut."""
    if v > 0.9:
        return (0.12, 0.25, 0.55, 1)
    if 0.3 < u < 0.7 and 0.1 < v < 0.8:
        if u < 0.34 or u > 0.66:
            return (0.16, 0.32, 0.62, 1)          # volets
        return (0.1, 0.13, 0.17, 1)
    return (0.95, 0.95, 0.93, 1)


def arcade_fill(u, v):
    """Rez-de-chaussée à arcades : arc sombre dans un mur blanc."""
    x = (u % 1) - 0.5
    top = 0.62 + 0.25 * math.sqrt(max(0.0, 0.16 - x * x)) / 0.4
    if abs(x) < 0.4 and v < top:
        return (0.18, 0.18, 0.2, 1)
    return (0.96, 0.96, 0.94, 1)


def wagon_fill(u, v):
    """Tôle de wagon couvert : brun rouille, nervures verticales."""
    k = 0.85 + 0.15 * math.sin(u * 2 * math.pi)
    return (0.42 * k, 0.24 * k, 0.13 * k, 1)


T_BAL = image("t_balcons", 64, 64, balcony_fill, os.path.join(BUILD, "balcons.png"))
T_DIA = image("t_losanges", 64, 64, diamond_fill, os.path.join(BUILD, "losanges.png"))
T_CUR = image("t_rideau", 64, 64, curtain_fill, os.path.join(BUILD, "rideau.png"))
T_MAI = image("t_mairie", 64, 64, mairie_fill, os.path.join(BUILD, "mairie.png"))
T_ARC = image("t_arcades", 64, 64, arcade_fill, os.path.join(BUILD, "arcades.png"))
T_WAG = image("t_wagon", 16, 8, wagon_fill, os.path.join(BUILD, "wagon.png"))

M_WHITE = material("blanc", (0.93, 0.93, 0.9), 0.8)
M_BAL = material("baies_hotel", (1, 1, 1), 0.2, 0.1, tex=T_BAL)
M_DIA = material("tour_losanges", (1, 1, 1), 0.7, tex=T_DIA)
M_GLASSRAIL = material("garde_corps_verre", (0.55, 0.7, 0.72), 0.1, 0.3)
M_ROOF = material("toit", (0.6, 0.59, 0.56), 0.95)
M_METAL = material("metal", (0.55, 0.56, 0.58), 0.4, 0.8)
M_CUR = material("mur_rideau", (1, 1, 1), 0.08, 0.4, tex=T_CUR)
M_LANT = material("lanterne", (0.5, 0.78, 0.8), 0.06, 0.3)
M_MAI = material("facade_mairie", (1, 1, 1), 0.8, tex=T_MAI)
M_ARC = material("arcades", (1, 1, 1), 0.8, tex=T_ARC)
M_BLUE = material("bleu_mairie", (0.12, 0.25, 0.55), 0.6)
M_GREEN = material("drapeau_vert", (0.0, 0.55, 0.25), 0.8)
M_YEL = material("drapeau_jaune", (0.98, 0.83, 0.1), 0.8)
M_RED = material("drapeau_rouge", (0.85, 0.1, 0.1), 0.8)


# ================================================================== grand hôtel à balcons
B = Builder()
FL, FH, GF = 8, 3.2, 4.6


def rounded(cx, cy, sx, sy, r, seg=5):
    """Rectangle aux coins arrondis (sens trigo)."""
    pts = []
    for (ox, oy, a0) in ((sx / 2 - r, -sy / 2 + r, -90), (sx / 2 - r, sy / 2 - r, 0),
                         (-sx / 2 + r, sy / 2 - r, 90), (-sx / 2 + r, -sy / 2 + r, 180)):
        for i in range(seg + 1):
            a = math.radians(a0 + 90 * i / seg)
            pts.append((cx + ox + r * math.cos(a), cy + oy + r * math.sin(a)))
    return pts


for side, cx in ((-1, -15.5), (1, 15.5)):
    body = rect(cx, 0, 24, 15)
    prism(B, body, 0, GF, 1, u_m=4.0, v_m=GF)                                     # rez vitré
    prism(B, body, GF, GF + FL * FH, 1, roof_mat=3, u_m=4.0, v_m=FH, v0=-GF / FH)
    for f in range(FL + 1):                                                        # balcons filants
        z = GF + f * FH
        slab = rounded(cx, -0.9, 25.6, 16.8, 2.2)
        prism(B, slab, z - 0.22, z, 0, roof_mat=0)
        if f < FL:
            prism(B, rounded(cx, -0.9, 25.4, 16.6, 2.1), z, z + 1.0, 2)           # garde-corps vitré
    prism(B, rounded(cx, 0, 24.6, 15.6, 1.5), GF + FL * FH, GF + FL * FH + 1.4, 0, roof_mat=3)
# tour centrale grise à losanges, demi-cylindre vers la piscine
tower = rect(0, 0.5, 7, 15)
H = GF + FL * FH + 3.5
prism(B, tower, 0, H, 4, roof_mat=3, u_m=3.5, v_m=3.5)
arc = [(3.5 * math.cos(a), -7 + 3.5 * math.sin(a)) for a in (math.pi + math.pi * i / 10 for i in range(11))]
prism(B, list(reversed(arc)), 0, H, 4, roof_mat=3, u_m=3.5, v_m=3.5)
prism(B, rect(0, 0.5, 7.6, 15.6), H, H + 0.8, 0, roof_mat=0)
box(B, 0, -10.5, 3.6, 14, 5, 0.4, 0)                                             # auvent d'entrée
hotel = done(B, "hotel_balcons", [M_WHITE, M_BAL, M_GLASSRAIL, M_ROOF, M_DIA], "hotel_balcons.glb")


# ================================================================== bureaux turquoise
B = Builder()
TW, TD, TH = 30.0, 20.0, 19.0
# façade avant légèrement bombée
front = [(-TW / 2 + TW * i / 12, -TD / 2 - 1.6 * math.sin(math.pi * i / 12)) for i in range(13)]
ring = front + [(TW / 2, TD / 2), (-TW / 2, TD / 2)]
prism(B, ring, 0, TH, 1, roof_mat=2, u_m=3.0, v_m=TH / 6)
for (x, y) in ((-TW / 2 - 1.2, -2), (TW / 2 + 1.2, -2)):                          # casquettes latérales
    box(B, x, y, 9, 2.4, 6, 0.4, 0)
    box(B, x, y, 9.4, 0.3, 6, 2.6, 0)
# couronne blanche ajourée puis lanterne octogonale vitrée
crown = [(p[0] * 0.92, p[1] * 0.92 + 0.6) for p in ring]
prism(B, crown, TH, TH + 2.6, 0, roof_mat=2)
for i in range(14):
    x = -12 + i * 1.85
    box(B, x, -TD / 2 * 0.92 - 0.9, TH + 2.6, 0.25, 0.6, 1.6, 0)
oct8 = [(7 * math.cos(math.pi / 8 + i * math.pi / 4), 2 + 7 * math.sin(math.pi / 8 + i * math.pi / 4)) for i in range(8)]
prism(B, oct8, TH + 2.6, TH + 6.4, 3, roof_mat=0, u_m=3, v_m=3)
prism(B, [(x * 1.06, (y - 2) * 1.06 + 2) for x, y in oct8], TH + 6.4, TH + 7.0, 0, roof_mat=0)
for (x, y) in ((-10, -6), (10, -6)):                                              # panneaux solaires sur mâts
    tube(B, [(x, y - 7, 0), (x, y - 7, 6)], [0.1, 0.08], 6, 4)
    box(B, x, y - 7, 6, 2.2, 1.2, 0.08, 4)
turq = done(B, "immeuble_turquoise", [M_WHITE, M_CUR, M_ROOF, M_LANT, M_METAL], "immeuble_turquoise.glb")


# ================================================================== hôtel de ville
B = Builder()
MW, MD = 46.0, 15.0
main = rect(0, 0, MW, MD)
prism(B, main, 0, 4.6, 1, u_m=4.6, v_m=4.6)                                      # arcades
prism(B, main, 4.6, 4.6 + 2 * 3.6, 2, roof_mat=3, u_m=3.8, v_m=3.6, v0=-4.6 / 3.6)
top = 4.6 + 7.2
prism(B, rect(0, 0, MW + 0.5, MD + 0.5), top, top + 0.9, 4, roof_mat=3)          # acrotère bleu
for z in (4.6, 8.2):                                                              # balcons à garde-corps
    box(B, 0, -MD / 2 - 0.7, z - 0.2, MW, 1.4, 0.2, 0)
    for i in range(int(MW / 0.5)):
        box(B, -MW / 2 + 0.25 + i * 0.5, -MD / 2 - 1.35, z, 0.05, 0.05, 1.0, 4)
    box(B, 0, -MD / 2 - 1.35, z + 1.0, MW, 0.08, 0.08, 4)
# avant-corps central plus haut avec fronton
prism(B, rect(0, -1, 10, MD + 2), 0, top + 2.5, 0, roof_mat=3)
box(B, 0, -MD / 2 - 2.1, top + 1.2, 10.5, 0.3, 0.5, 4)
tube(B, [(-3, -MD / 2 - 2.2, top + 2.5), (-3, -MD / 2 - 2.2, top + 8)], [0.06, 0.05], 6, 0)
for k, m in enumerate((5, 6, 7)):                                                 # drapeau en diagonale simplifié
    box(B, -3 + 0.9 + k * 0.6, -MD / 2 - 2.2, top + 6.4, 0.6, 0.04, 1.4, m)
mairie = done(B, "mairie", [M_WHITE, M_ARC, M_MAI, M_ROOF, M_BLUE, M_GREEN, M_YEL, M_RED], "mairie.glb")


# ================================================================== train CFCO
B = Builder()
M_TYRE = material("roue_acier", (0.15, 0.15, 0.16), 0.5, 0.8)
M_LOCO = material("loco_verte", (0.1, 0.36, 0.2), 0.45, 0.2)
M_LOCO2 = material("loco_jaune", (0.95, 0.72, 0.1), 0.45, 0.1)
M_WAG = material("wagon_brun", (1, 1, 1), 0.85, 0.2, tex=T_WAG)
M_DARK = material("chassis", (0.08, 0.08, 0.09), 0.7, 0.4)
M_WIN = material("vitre_loco", (0.05, 0.07, 0.09), 0.06, 0.3)
GAUGE = 1.067
y = 0.0
# locomotive : capot long, cabine à l'avant (vers -Y)
L = 15.0
box(B, 0, y + L / 2, 1.0, 2.8, L, 0.35, 3)                                       # châssis
box(B, 0, y + 2.2, 1.35, 2.9, 3.4, 2.8, 0)                                       # cabine
box(B, 0, y + 0.45, 3.0, 2.7, 0.08, 0.9, 4)                                      # pare-brise
box(B, 0, y + L / 2 + 1.8, 1.35, 2.3, L - 5, 2.3, 0)                             # capot moteur
box(B, 0, y + 0.45, 1.35, 2.92, 0.1, 0.5, 1)                                     # bande jaune avant
box(B, 0, y + L / 2 + 1.8, 2.0, 2.34, L - 5, 0.35, 1)                            # bande jaune latérale
box(B, 0, y + 2.2, 4.15, 3.0, 3.6, 0.15, 3)                                      # toit cabine
for yy in (y + 2.5, y + 4.0, y + L - 4.0, y + L - 2.5):
    wheel(B, 0, yy, 0.45, GAUGE + 0.1, 2, 3)
y += L + 1.0
for w in range(3):                                                                # wagons couverts
    WL = 13.0
    box(B, 0, y + WL / 2, 1.0, 2.6, WL, 0.3, 3)
    prism(B, rect(0, y + WL / 2, 2.8, WL - 0.4), 1.3, 3.8, 2, u_m=0.4, v_m=2.5)
    box(B, 0, y + WL / 2, 3.8, 2.9, WL - 0.2, 0.25, 3, top_scale=0.92)
    for yy in (y + 1.6, y + 2.8, y + WL - 2.8, y + WL - 1.6):
        wheel(B, 0, yy, 0.4, GAUGE + 0.1, 2, 3)
    y += WL + 0.8
train = done(B, "train_cfco", [M_LOCO, M_LOCO2, M_WAG, M_DARK, M_WIN], "train_cfco.glb")

for f, (w, d, h) in DIMS.items():
    print(f"[dims] {f}: largeur {w:.1f} m, profondeur {d:.1f} m, hauteur {h:.1f} m")

if preview_args:
    render_preview(preview_args[0], [(hotel, (-60, 0, 0)), (turq, (0, 0, 0)), (mairie, (55, 0, 0)), (train, (0, -40, 0))],
                   (0, -150, 60), (0, 0, 12), size=(1600, 800), lens=30)
