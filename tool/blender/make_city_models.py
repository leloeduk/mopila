"""Bâtiments et véhicules de Pointe-Noire fabriqués dans Blender, d'après des photos du centre-ville.

Bâtiments (façade vers -Y dans Blender = +Z dans le jeu, centrés, pied à z = 0) :
  - assets/models/immeuble_courbe.glb    bureaux blancs en arc, bandeaux et tour centrale à antennes
  - assets/models/tour_mayombe.glb       tour d'habitation crème de 16 étages, bande brune décorée
  - assets/models/tour_verre_bleue.glb   immeuble de bureaux en verre bleu entre deux tours blanches
  - assets/models/immeuble_verre_vert.glb immeuble de bureaux en verre vert
Véhicules (nez vers -Y = +Z dans le jeu, roues au sol, centrés) :
  - assets/models/bus_ligne.glb          autocar de ligne interurbain (12 m)
  - assets/models/camion_conteneur.glb   tracteur et semi-remorque porte-conteneur 40 pieds (16,6 m)
  - assets/models/moto_taxi.glb          moto avec son conducteur casqué
  - assets/models/velo.glb               vélo avec son cycliste

Usage (depuis la racine du projet) :
  blender --background --factory-startup --python tool/blender/make_city_models.py [-- APERCU_BATIMENTS.png APERCU_VEHICULES.png]

Les dimensions affichées à la fin sont reprises dans lib/drive/glb_models.dart (LandmarkFit, GlbFit).
Création originale du projet Mopila : aucune marque ni logo réel.
"""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bpy, math, random
from kit import (BUILD, TEXTURES, Builder, box, disc_cyl, export, image, material, prism, recenter, rect,
                 render_preview, sphere, tube, wheel)

argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
only = next((a[5:] for a in argv if a.startswith("only:")), None)
preview_args = [a for a in argv if not a.startswith("only:")]
bpy.ops.wm.read_factory_settings(use_empty=True)
rng = random.Random(11)
DIMS = {}


def done(B, name, mats, file):
    ob = B.build(name, mats)
    DIMS[file] = recenter(ob)
    if only is None or file == only:
        export([ob], file, "ville")
    return ob


# ================================================================== textures de façade
def office_fill(u, v):
    """Un étage de bureaux (v de bas en haut) : allège blanche puis bandeau vitré à meneaux."""
    if v < 0.3 or v > 0.94:
        k = 0.82 if v < 0.04 else 0.95
        return (0.93 * k, 0.93 * k, 0.9 * k, 1)
    if (u * 4) % 1 < 0.05:
        return (0.78, 0.79, 0.8, 1)
    r = 0.1 + 0.12 * (v - 0.3)
    return (0.12 + r * 0.5, 0.2 + r, 0.27 + r, 1)


def mayombe_fill(u, v):
    """Une travée d'habitation (3,2 m x 3,1 m) : mur crème, fenêtre encadrée, garde-corps."""
    wall = (0.87, 0.79, 0.6)
    if 0.24 < u < 0.76 and 0.3 < v < 0.86:
        if u < 0.27 or u > 0.73 or v < 0.33 or v > 0.83:
            return (0.94, 0.92, 0.86, 1)
        if abs(u - 0.5) < 0.012:
            return (0.85, 0.85, 0.82, 1)
        return (0.14, 0.16, 0.19, 1)
    if 0.14 < u < 0.86 and 0.04 < v < 0.3:
        if v < 0.07 or v > 0.27 or (u * 18) % 1 < 0.12:
            return (0.95, 0.93, 0.88, 1)
        return (wall[0] * 0.8, wall[1] * 0.8, wall[2] * 0.8, 1)
    n = 0.015 * math.sin(u * 40 + v * 13)
    return (wall[0] + n, wall[1] + n, wall[2] + n, 1)


def motif_fill(u, v):
    """Bande décorative brune : losanges ocre."""
    d = abs((u * 2) % 1 - 0.5) + abs((v * 2) % 1 - 0.5)
    if 0.34 < d < 0.42:
        return (0.85, 0.6, 0.3, 1)
    return (0.42, 0.24, 0.13, 1) if d < 0.34 else (0.33, 0.18, 0.1, 1)


def glass_fill(base):
    def fill(u, v):
        if u < 0.05 or v < 0.06:
            return (0.72, 0.74, 0.77, 1)
        streak = 0.12 if 0.25 < (u + v * 0.6) % 1 < 0.38 else 0.0
        k = 0.75 + 0.35 * v + streak
        return (min(1, base[0] * k), min(1, base[1] * k), min(1, base[2] * k), 1)
    return fill


def container_fill(u, v):
    """Tôle ondulée de conteneur (une ondulation par texture en u)."""
    k = 0.8 + 0.2 * math.sin(u * 2 * math.pi)
    return (0.1 * k, 0.27 * k, 0.52 * k, 1)


T_OFFICE = image("t_bureaux", 64, 64, office_fill, os.path.join(BUILD, "bureaux.png"))
T_MAYOMBE = image("t_mayombe", 256, 256, mayombe_fill, os.path.join(BUILD, "mayombe.png"))
T_MOTIF = image("t_motif", 256, 256, motif_fill, os.path.join(BUILD, "motif.png"))
T_BLUE = image("t_verre_bleu", 32, 64, glass_fill((0.12, 0.36, 0.72)), os.path.join(BUILD, "verre_bleu.png"))
T_GREEN = image("t_verre_vert", 32, 64, glass_fill((0.1, 0.42, 0.33)), os.path.join(BUILD, "verre_vert.png"))
T_CONT = image("t_conteneur", 16, 8, container_fill, os.path.join(BUILD, "conteneur.png"))

M_WHITE = material("beton_blanc", (0.93, 0.93, 0.9), 0.8)
M_OFFICE = material("facade_bureaux", (1, 1, 1), 0.35, tex=T_OFFICE)
M_YELLOW = material("pilastre_jaune", (0.93, 0.68, 0.2), 0.7)
M_ROOF = material("toit_terrasse", (0.6, 0.59, 0.56), 0.95)
M_METAL = material("metal_gris", (0.55, 0.56, 0.58), 0.4, 0.8)
M_GLASS = material("vitre_sombre", (0.08, 0.12, 0.16), 0.08, 0.2)
M_MAY = material("facade_mayombe", (1, 1, 1), 0.85, tex=T_MAYOMBE)
M_MOTIF = material("bande_motif", (1, 1, 1), 0.8, tex=T_MOTIF)
M_BLUE = material("verre_bleu", (1, 1, 1), 0.12, 0.3, tex=T_BLUE)
M_GREEN = material("verre_vert", (1, 1, 1), 0.12, 0.3, tex=T_GREEN)
M_GREY = material("beton_gris", (0.6, 0.6, 0.6), 0.85)


# ================================================================== bureaux blancs en arc
B = Builder()
RC, RF, RB, AMAX, SEG = 50.0, 50.0, 36.0, 0.68, 24


def arc_ring(rf, rb):
    front = [(rf * math.sin(a), RC - rf * math.cos(a)) for a in (-AMAX + 2 * AMAX * i / SEG for i in range(SEG + 1))]
    back = [(rb * math.sin(a), RC - rb * math.cos(a)) for a in (AMAX - 2 * AMAX * i / SEG for i in range(SEG + 1))]
    return front + back


ring = arc_ring(RF, RB)
z = 0.0
for f in range(5):
    fh = 4.2 if f == 0 else 3.4
    prism(B, ring, z, z + fh, 1, u_m=3.0, v_m=fh, v0=-z / fh)
    z += fh
    prism(B, arc_ring(RF + 0.6, RB - 0.6), z - 0.3, z + 0.05, 0, roof_mat=0 if f == 4 else None)   # bandeau saillant
prism(B, arc_ring(RF - 0.3, RB + 0.3), z, z + 1.0, 0, roof_mat=3)                                      # acrotère
TOP = z
# tour centrale
prism(B, rect(0, 6, 14, 14), 0, 26, 1, roof_mat=3, u_m=3.5, v_m=3.4)
for x in (-7, 7):
    box(B, x, -1, 0, 0.9, 0.9, 26.5, 2)                       # pilastres jaunes
prism(B, rect(0, 6, 15, 15), 26, 26.8, 0, roof_mat=0)
box(B, 0, 6, 26.8, 6, 6, 3, 0)                                 # local technique
tube(B, [(0, 6, 29.8), (0, 6, 38)], [0.25, 0.08], 8, 4)       # mât d'antennes
for h, r in ((33, 0.7), (35.5, 0.5)):
    disc_cyl(B, r, h, 0.08, 12, 4, cx=0.6, cy=6)
# marquise d'entrée sur poteaux jaunes
box(B, 0, -6, 4.2, 12, 8, 0.6, 0)
for x in (-5, 5):
    for y in (-9.3, -3):
        disc_cyl(B, 0.25, 0, 4.2, 10, 2, cx=x, cy=y)
box(B, 0, -2.2, 0, 6, 2.5, 3.6, 5)                             # sas vitré
courbe = done(B, "immeuble_courbe", [M_WHITE, M_OFFICE, M_YELLOW, M_ROOF, M_METAL, M_GLASS], "immeuble_courbe.glb")


# ================================================================== tour d'habitation crème
B = Builder()
W, D, FL, FH, GF = 22.0, 15.0, 16, 3.1, 4.5
main = rect(0, 0, W, D)
prism(B, main, 0, GF, 1, u_m=3.0, v_m=GF)                                # rez-de-chaussée commerces
prism(B, main, GF, GF + FL * FH, 0, roof_mat=3, u_m=3.2, v_m=FH, v0=-GF / FH)
top = GF + FL * FH
prism(B, rect(0, 0, W + 0.4, D + 0.4), top, top + 1.2, 6, roof_mat=3)  # acrotère
prism(B, rect(-7.5, -D / 2 - 0.3, 2.4, 0.7), GF, top + 2.5, 2, roof_mat=2, u_m=2.4, v_m=2.4)   # bande décorée
prism(B, rect(W / 2 + 0.3, -1, 0.7, 2.4), GF, top + 2.5, 2, roof_mat=2, u_m=2.4, v_m=2.4)
for f in range(FL):                                            # balcons du pignon
    zb = GF + f * FH
    for y in (-4.5, 3.5):
        box(B, W / 2 + 0.7, y, zb, 1.4, 3.6, 0.18, 6)
        box(B, W / 2 + 1.35, y, zb + 0.18, 0.1, 3.6, 1.0, 6)
# Balcons repetes sur la facade principale, visibles sur la reference.
# Les dalles restent dans l'emprise existante pour conserver le gabarit runtime.
for f in range(FL):
    zb = GF + f * FH
    for bay in range(7):
        x = -9.0 + bay * 3.0
        box(B, x, -7.72, zb, 2.65, 0.46, 0.16, 6)
        box(B, x, -7.94, zb + 0.48, 2.65, 0.045, 0.74, 6)
        for post_x in (x - 1.25, x, x + 1.25):
            box(B, post_x, -7.94, zb + 0.48, 0.045, 0.045, 0.74, 4)
box(B, 2, 1, top + 1.2, 7, 6, 3.2, 6)                         # machinerie d'ascenseur
tube(B, [(6, 3, top + 1.2), (6, 3, top + 12)], [0.35, 0.1], 6, 4)
prism(B, rect(-W / 2 - 6, 2, 12, 11), 0, 9.5, 0, roof_mat=3, u_m=3.2, v_m=FH, v0=0.2)   # annexe basse
box(B, -W / 2 - 6, -4.5, 3.4, 12, 2.5, 0.25, 6)               # auvent de l'annexe
mayombe = done(B, "tour_mayombe", [M_MAY, M_OFFICE, M_MOTIF, M_ROOF, M_METAL, M_GLASS, M_WHITE], "tour_mayombe.glb")


# ================================================================== bureaux en verre bleu
B = Builder()
CW, CD, H = 24.0, 16.0, 34.0
prism(B, rect(0, 0, CW - 1, CD - 1), 0, 4.5, 2, u_m=3.0, v_m=4.5)                # hall
prism(B, rect(0, 0, CW, CD), 4.5, H, 1, roof_mat=3, u_m=1.5, v_m=3.6, v0=-4.5 / 3.6)
prism(B, rect(0, 0, CW + 0.6, CD + 0.6), H, H + 1.6, 0, roof_mat=3)                  # corniche blanche
for x in (-CW / 2 - 2.5, CW / 2 + 2.5):
    prism(B, rect(x, 0, 5, CD + 1), 0, H + 3, 0, roof_mat=None)                      # tours blanches
    prism(B, rect(x, -0.2, 1.4, CD + 1.1), 4.5, H, 1, u_m=1.4, v_m=3.6)              # fente vitrée
    prism(B, rect(x, 0, 5.4, CD + 1.4), H + 3, H + 7, 1, roof_mat=0, u_m=1.5, v_m=2.0)   # couronne vitrée
box(B, 4, 2, H + 1.6, 6, 5, 2.6, 4)
for (x, r) in ((-6, 1.0), (-2.5, 0.7)):
    disc_cyl(B, r, H + 1.6, 0.12, 14, 4, cx=x, cy=3)                                # paraboles
tube(B, [(8, -3, H + 1.6), (8, -3, H + 10)], [0.25, 0.08], 6, 4)
bleue = done(B, "tour_verre_bleue", [M_WHITE, M_BLUE, M_OFFICE, M_ROOF, M_METAL], "tour_verre_bleue.glb")


# ================================================================== bureaux en verre vert
B = Builder()
VW, VD, VH = 22.0, 18.0, 23.0
prism(B, rect(0, 0, VW, VD), 0, 4.2, 2, u_m=3.0, v_m=4.2)                       # rez gris vitré
prism(B, rect(0, 0, VW, VD), 4.2, VH, 1, roof_mat=3, u_m=1.5, v_m=3.8, v0=-4.2 / 3.8)
for x in (-VW / 2, VW / 2):
    for y in (-VD / 2, VD / 2):
        box(B, x, y, 0, 0.9, 0.9, VH + 0.3, 0)                                     # poteaux d'angle
prism(B, rect(0, 0, VW + 0.6, VD + 0.6), VH, VH + 1.0, 0, roof_mat=3)
box(B, -3, 2, VH + 1.0, 7, 6, 2.8, 4)
box(B, 0, -VD / 2 - 2.5, 3.8, VW - 4, 5, 0.35, 0)                                  # auvent
vert = done(B, "immeuble_verre_vert", [M_GREY, M_GREEN, M_OFFICE, M_ROOF, M_METAL], "immeuble_verre_vert.glb")


# ================================================================== véhicules
M_TYRE = material("pneu", (0.05, 0.05, 0.05), 0.9)
M_RIM = material("jante", (0.7, 0.7, 0.72), 0.3, 0.9)
M_BODY_W = material("carrosserie_blanche", (0.92, 0.92, 0.9), 0.3, 0.1)
M_BLUE_S = material("bande_bleue", (0.05, 0.2, 0.55), 0.35)
M_RED_S = material("bande_rouge", (0.75, 0.08, 0.06), 0.35)
M_WIN = material("vitres", (0.05, 0.07, 0.09), 0.06, 0.3)
M_BLACK = material("noir", (0.04, 0.04, 0.04), 0.6)
M_LIGHT = material("phare", (0.95, 0.95, 0.85), 0.2, emit=(0.4, 0.4, 0.35))
M_SIGN = material("girouette", (0.95, 0.55, 0.1), 0.4, emit=(0.8, 0.4, 0.05))
M_CAB = material("cabine_rouge", (0.62, 0.07, 0.05), 0.3, 0.2)
M_CONT = material("conteneur", (1, 1, 1), 0.7, 0.3, tex=T_CONT)
M_CHASSIS = material("chassis", (0.12, 0.12, 0.13), 0.7, 0.4)
M_SKIN = material("peau", (0.33, 0.2, 0.12), 0.7)
M_PANTS = material("pantalon", (0.08, 0.12, 0.25), 0.9)
M_SHIRT = material("chemise_rouge", (0.75, 0.15, 0.1), 0.9)
M_SHIRT2 = material("chemise_jaune", (0.95, 0.75, 0.15), 0.9)
M_HELMET = material("casque", (0.05, 0.05, 0.06), 0.25, 0.2)
M_FRAME = material("cadre_velo", (0.1, 0.45, 0.75), 0.4, 0.5)


def rider(B, hip, knee, foot, shoulder, hand, head, shirt, helmet=True):
    """Personnage assis : jambes, buste, bras et tête (casque si helmet)."""
    for s in (-1, 1):
        h = (hip[0] * s, hip[1], hip[2]); k = (knee[0] * s, knee[1], knee[2]); f = (foot[0] * s, foot[1], foot[2])
        tube(B, [h, k], [0.085, 0.07], 6, 2, cap=False)
        tube(B, [k, f], [0.065, 0.055], 6, 2)
        sh = (shoulder[0] * s, shoulder[1], shoulder[2]); hd = (hand[0] * s, hand[1], hand[2])
        tube(B, [sh, hd], [0.06, 0.045], 6, shirt)
    torso_bot = (0, hip[1], hip[2] + 0.05)
    torso_top = (0, shoulder[1], shoulder[2])
    tube(B, [torso_bot, torso_top], [0.17, 0.19], 8, shirt)
    hc = head
    sphere(B, hc, 0.11, 0)
    if helmet:
        sphere(B, (hc[0], hc[1] + 0.01, hc[2] + 0.03), 0.135, 3, seg=10, rings=6, sz=0.95)


# ---------------------------------------------------------------- autocar de ligne
B = Builder()
L2, WB = 6.0, 1.25
box(B, 0, 0, 0.45, 2 * WB, 2 * L2, 1.1, 0, bottom=True)                        # caisse basse blanche
box(B, 0, 0, 1.55, 2 * WB - 0.04, 2 * L2 - 0.1, 1.25, 1)                       # bandeau vitré
box(B, 0, 0.05, 2.8, 2 * WB, 2 * L2 - 0.1, 0.45, 0, top_scale=0.96)             # toit
for s in (-1, 1):
    box(B, s * (WB + 0.005), 0.4, 0.85, 0.02, 2 * L2 - 1.2, 0.28, 2)          # bande bleue
    box(B, s * (WB + 0.005), 0.4, 1.17, 0.02, 2 * L2 - 1.2, 0.08, 3)          # filet rouge
    for y in (-3.2, -0.6, 2.0, 4.6):                                            # montants de vitres
        box(B, s * (WB - 0.005), y, 1.55, 0.04, 0.14, 1.25, 0)
    box(B, s * (WB + 0.25), -L2 + 0.4, 2.0, 0.08, 0.15, 0.45, 4)              # rétroviseurs
    box(B, s * 0.85, -L2 - 0.005, 0.7, 0.4, 0.02, 0.22, 5)                    # phares
box(B, 0, -L2 - 0.04, 0.45, 2 * WB, 0.12, 0.3, 4)                               # pare-chocs
box(B, 0, -L2 - 0.005, 2.62, 1.6, 0.02, 0.2, 6)                                # girouette
for y in (-3.9, 3.4, 4.6):
    for s in (-1, 1):
        wheel(B, s * 1.02, y, 0.5, 0.34, 7, 8)
bus = done(B, "bus_ligne", [M_BODY_W, M_WIN, M_BLUE_S, M_RED_S, M_BLACK, M_LIGHT, M_SIGN, M_TYRE, M_RIM], "bus_ligne.glb")

# ---------------------------------------------------------------- tracteur et porte-conteneur
B = Builder()
box(B, 0, 0, 0.6, 1.9, 16.4, 0.4, 4)                                           # châssis
box(B, 0, -7.05, 1.0, 2.5, 2.3, 2.1, 0, bottom=True)                           # cabine
box(B, 0, -7.0, 3.1, 2.45, 2.2, 0.55, 0, top_scale=0.92)                        # pavillon
box(B, 0, -8.21, 2.15, 2.2, 0.02, 0.95, 1)                                      # pare-brise
for s in (-1, 1):
    box(B, s * 1.255, -7.6, 2.15, 0.02, 0.9, 0.8, 1)                           # vitres latérales
    box(B, s * 1.45, -7.9, 2.0, 0.06, 0.12, 0.6, 4)                            # rétroviseurs
    box(B, s * 0.9, -8.21, 1.25, 0.35, 0.02, 0.18, 6)                          # phares
    box(B, s * 1.1, -5.6, 1.0, 0.25, 0.6, 2.9, 4)                              # échappement / carénage
box(B, 0, -8.22, 1.05, 1.5, 0.02, 0.8, 4)                                       # calandre
box(B, 0, -8.25, 0.6, 2.5, 0.15, 0.4, 4)                                        # pare-chocs
prism(B, rect(0, 0.5, 2.44, 12.2), 1.25, 3.85, 2, roof_mat=2, u_m=0.3, v_m=2.6)  # conteneur 40 pieds
for y in (-5.6, 6.6):
    box(B, 0, y, 1.25, 2.46, 0.12, 2.62, 4)                                     # cadres d'extrémité
for y in (-7.3, -4.9, -3.6, 4.4, 5.7, 7.0):
    for s in (-1, 1):
        wheel(B, s * 1.0, y, 0.52, 0.5 if y > -7 else 0.32, 3, 5)
truck = done(B, "camion_conteneur", [M_CAB, M_WIN, M_CONT, M_TYRE, M_CHASSIS, M_RIM, M_LIGHT], "camion_conteneur.glb")

# ---------------------------------------------------------------- moto-taxi et son conducteur
B = Builder()
for y in (-0.68, 0.68):
    wheel(B, 0, y, 0.31, 0.12, 4, 5, sides=16)
tube(B, [(0, -0.68, 0.31), (0, -0.55, 0.95)], [0.03, 0.03], 6, 5, cap=False)     # fourche
tube(B, [(-0.36, -0.52, 1.0), (0.36, -0.52, 1.0)], [0.02, 0.02], 6, 4)          # guidon
box(B, 0, -0.2, 0.55, 0.26, 0.5, 0.32, 6)                                       # réservoir et carénage
box(B, 0, -0.1, 0.32, 0.3, 0.5, 0.28, 5)                                        # moteur
box(B, 0, 0.33, 0.68, 0.28, 0.62, 0.12, 4)                                      # selle
tube(B, [(0, 0.1, 0.4), (0, 0.68, 0.31)], [0.025, 0.025], 6, 5, cap=False)       # bras oscillant
box(B, 0, -0.62, 0.85, 0.16, 0.06, 0.12, 7)                                     # phare
box(B, 0, 0.72, 0.62, 0.22, 0.18, 0.05, 6)                                      # garde-boue arrière
rider(B, hip=(0.13, 0.2, 0.82), knee=(0.2, -0.22, 0.72), foot=(0.2, -0.12, 0.32), shoulder=(0.2, 0.0, 1.34),
      hand=(0.34, -0.5, 1.02), head=(0, -0.06, 1.55), shirt=1)
moto = done(B, "moto_taxi", [M_SKIN, M_SHIRT, M_PANTS, M_HELMET, M_BLACK, M_METAL, M_CAB, M_LIGHT], "moto_taxi.glb")

# ---------------------------------------------------------------- vélo et cycliste
B = Builder()
for y in (-0.53, 0.53):
    wheel(B, 0, y, 0.34, 0.04, 4, 5, sides=18)
bb = (0, 0.02, 0.32)
for a, b in (((0, 0.53, 0.34), bb), (bb, (0, 0.2, 0.82)), ((0, 0.53, 0.34), (0, 0.2, 0.82)),
             (bb, (0, -0.38, 0.78)), ((0, 0.2, 0.8), (0, -0.38, 0.8)), ((0, -0.53, 0.34), (0, -0.4, 0.95))):
    tube(B, [a, b], [0.022, 0.022], 6, 6, cap=False)
tube(B, [(-0.27, -0.4, 0.98), (0.27, -0.4, 0.98)], [0.015, 0.015], 6, 4)
box(B, 0, 0.22, 0.86, 0.12, 0.24, 0.05, 4)                                      # selle
rider(B, hip=(0.11, 0.2, 0.9), knee=(0.15, -0.1, 0.62), foot=(0.15, 0.02, 0.2), shoulder=(0.19, -0.05, 1.42),
      hand=(0.26, -0.4, 1.0), head=(0, -0.1, 1.62), shirt=1, helmet=False)
velo = done(B, "velo", [M_SKIN, M_SHIRT2, M_PANTS, M_HELMET, M_BLACK, M_METAL, M_FRAME], "velo.glb")

for k, (x, y, h) in DIMS.items():
    print(f"[ville] {k}: largeur {x:.2f} m, longueur/profondeur {y:.2f} m, hauteur {h:.2f} m")

# ================================================================== aperçus (facultatifs)
if len(preview_args) >= 1:
    for o in (bus, truck, moto, velo):
        o.hide_render = True
    render_preview(preview_args[0], [(courbe, (-85, 10, 0)), (mayombe, (-25, 0, 0)), (bleue, (22, 0, 0)), (vert, (65, 0, 0))],
                   (-5, -150, 35), (-5, 0, 18))
if len(preview_args) >= 2:
    for o in (courbe, mayombe, bleue, vert):
        o.hide_render = True
    for o in (bus, truck, moto, velo):
        o.hide_render = False
    render_preview(preview_args[1], [(bus, (-9, 0, 0)), (truck, (-3, 3, 0)), (moto, (2.5, -4, 0)), (velo, (4.5, -4, 0))],
                   (12, -18, 4.5), (-2, 0, 1.4))
