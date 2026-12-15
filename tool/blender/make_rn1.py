"""Paysages de la RN1 et de Brazzaville, d'après les photos de référence.

Modèles (mètres, pieds à z = 0, façade vers -Y = +Z dans le jeu) :
  - assets/models/peage.glb           poste de péage RN1 de Lifoula : auvent sur
                                      4 voies, cabines, barrières levées,
                                      chevrons rouges et blancs, guérite
  - assets/models/peage_ngamandzambala.glb, peage_yie.glb   les deux autres
                                      postes de la RN1, même bâtiment, plaque
                                      de section différente (photos 19, 22, 23)
  - assets/models/peage_ville.glb     même poste, plaque « PÉAGE » : entrée et
                                      sortie de chaque ville
  - assets/models/tour_nabemba.glb    tour cylindrique brune à nervures, socle
                                      évasé, couronne et pylône (photo 01)
  - assets/models/pont_corniche.glb   pont à haubans blanc (pont du 15 Août,
                                      route de la Corniche ; photo 00)
  - assets/models/gare_nzoko.glb      agence Nzoko : hall vitré, bandeau jaune
  - assets/models/gare_ocean.glb      agence Ocean du Nord : hall vitré, bandeau
                                      vert (photos 18, 24, 25)

Couleurs relevées sur les photos. Aucun logo n'est dessiné : seuls les noms
des compagnies, en texte, comme sur les autocars.

Les matériaux du Builder sont désignés par leur indice dans la liste passée à
build() (convention de kit.py).

Usage (depuis la racine du projet) :
  blender --background --factory-startup --python tool/blender/make_rn1.py
"""
import math
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import bpy  # noqa: E402
argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
from kit import (  # noqa: E402
    BUILD, Builder, box, disc_cyl, export, material, prism, render_preview, tube,
)

FONT_PATH = r"C:\Users\LeloEduk\Documents\videos\assets\fonts\Poppins-Bold.ttf"
FONT = None


def hexc(h):
    """Couleur sRGB (#RRGGBB) -> linéaire, comme les rendus du jeu."""
    h = h.lstrip("#")
    out = []
    for i in (0, 2, 4):
        c = int(h[i:i + 2], 16) / 255.0
        out.append(c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4)
    return tuple(out)


def txt(body, size, x, y, z, mat, back=False, extrude=0.015):
    """Texte extrudé, posé dans le plan XZ, lisible depuis -Y (ou +Y si back)."""
    bpy.ops.object.text_add(location=(x, y, z))
    ob = bpy.context.object
    ob.data.body = body
    if FONT:
        ob.data.font = FONT
    ob.data.align_x = "CENTER"
    ob.data.align_y = "CENTER"
    ob.data.size = size
    ob.data.extrude = extrude
    ob.data.resolution_u = 2
    ob.rotation_euler = (math.radians(-90 if back else 90), 0, 0)
    if back:
        ob.scale = (-1, 1, 1)
    bpy.ops.object.convert(target="MESH")
    ob = bpy.context.object
    ob.data.materials.append(mat)
    return ob


def fin(B, ang, r0, r1, width, z0, z1, mat):
    """Nervure verticale : plaque radiale de rayon r0..r1 autour de l'axe."""
    ax, ay = math.cos(ang), math.sin(ang)
    tx, ty = -math.sin(ang), math.cos(ang)
    ring = []
    for rr, side in ((r0, -1), (r1, -1), (r1, 1), (r0, 1)):
        ring.append((ax * rr + tx * side * width / 2, ay * rr + ty * side * width / 2))
    prism(B, ring, z0, z1, mat, roof_mat=mat)


# ====================================================================== péage
def peage(section="N°2 LIFOULA"):
    A = material("peage_asphalte", hexc("#3A3A3C"), 0.95)
    C = material("peage_beton", hexc("#C9C6BE"), 0.85)
    W = material("peage_blanc", hexc("#F2F1EC"), 0.65)
    BL = material("peage_bleu", hexc("#1F5FA8"), 0.45)
    RD = material("peage_rouge", hexc("#C0392B"), 0.6)
    DK = material("peage_sombre", hexc("#2B2F33"), 0.6)
    GL = material("peage_vitre", hexc("#1B2A31"), 0.08)
    YL = material("peage_jaune", hexc("#E8B84B"), 0.7)
    I = {"A": 0, "C": 1, "W": 2, "BL": 3, "RD": 4, "DK": 5, "GL": 6, "YL": 7}
    B = Builder()
    parts = []

    box(B, 0, 1, 0, 46, 26, 0.12, I["A"])                   # plateforme
    for x in (-13.6, 13.6):                                 # rives blanches
        box(B, x, 0, 0.12, 0.25, 24, 0.02, I["W"])
    lane_centres = (-11.0, -3.65, 3.65, 11.0)
    for x in lane_centres:                    # arrêts devant les cabines
        box(B, x, -9.0, 0.12, 3.1, 0.28, 0.02, I["W"])

    # auvent + bandeau bleu et son enseigne
    box(B, 0, 0, 5.5, 44, 7.4, 0.45, I["C"])
    box(B, 0, -3.78, 5.95, 30, 0.18, 1.6, I["BL"])
    box(B, 0, 3.78, 5.95, 30, 0.18, 1.6, I["BL"])
    for s in (-1, 1):
        box(B, s * 15.0, 0, 5.95, 0.18, 7.4, 1.6, I["BL"])
    for x in (-18.0, -15.0, 15.0, 18.0):                    # poteaux
        for y in (-3.0, 3.0):
            box(B, x, y, 0.12, 0.55, 0.55, 5.4, I["C"])
    parts.append(txt("POSTE DE PÉAGE RN1", 1.0, 0, -3.90, 6.75, W))

    # The reference photos show an open steel truss carrying the sign and
    # individual lane signals under the canopy.
    for y in (-3.35, 3.35):
        for x in range(-21, 21, 2):
            tube(B, [(x, y, 5.76), (x + 2, y, 5.76)], [0.055, 0.055], 5, I["DK"])
            tube(B, [(x, y, 5.76), (x + 2, y, 4.95)], [0.045, 0.045], 5, I["C"])
            tube(B, [(x, y, 4.95), (x + 2, y, 5.76)], [0.045, 0.045], 5, I["C"])
    for x in (-21.0, 21.0):
        tube(B, [(x, -3.35, 4.95), (x, 3.35, 4.95)], [0.055, 0.055], 5, I["DK"])
    for i, x in enumerate(lane_centres):
        signal_mat = I["RD"] if i in (1, 2) else I["YL"]
        box(B, x, -2.0, 4.85, 0.78, 0.24, 0.34, I["DK"])
        box(B, x, -2.14, 4.85, 0.42, 0.06, 0.16, signal_mat)

    # plaque blanche de la section (N°2 LIFOULA, N°5 …) sous l'auvent
    box(B, 0.0, -3.86, 4.30, 15.0, 0.14, 1.1, I["W"])
    parts.append(txt(section, 0.56, 0.0, -3.95, 4.85, BL))

    # cabines
    for bx in lane_centres:
        box(B, bx, 0, 0.12, 1.70, 3.60, 0.35, I["C"])
        box(B, bx, 0, 0.47, 1.50, 2.90, 2.30, I["W"])
        box(B, bx, 0, 0.47, 1.56, 2.50, 1.15, I["GL"])
        box(B, bx, 0, 0.47, 1.54, 2.94, 0.20, I["RD"])
        box(B, bx, 0, 2.72, 1.95, 3.30, 0.16, I["DK"])
        for s in (-1, 1):                                   # barrières levées
            px = bx + s * 0.98
            box(B, px, -1.95, 0.12, 0.28, 0.28, 1.15, I["C"])
            for k in range(6):
                box(B, px, -1.95, 1.27 + k * 0.45, 0.15, 0.15, 0.45,
                    I["RD"] if k % 2 == 0 else I["W"])

    # Movable red-and-white dividers like those visible in the photos.
    for bx in (-11.0, 11.0):
        box(B, bx, -10.8, 0.45, 4.8, 0.68, 0.82, I["RD"])
        for k in range(4):
            box(B, bx - 1.5 + k * 1.0, -11.16, 0.47, 0.42, 0.04, 0.76, I["W"])

    # panneaux chevrons sur les épaules
    for sx in (-13.8, 13.8):
        box(B, sx, -8.4, 0.12, 0.18, 0.18, 1.35, I["C"])
        for k in range(6):
            box(B, sx - 1.85 + k * 0.74, -8.4, 1.30, 0.72, 0.10, 1.05,
                I["RD"] if k % 2 == 0 else I["W"])

    # guérite du péage (photo 23 : petit bâtiment jaune et bleu)
    box(B, -17.5, 7.6, 0.12, 8.0, 5.0, 3.0, I["C"])
    box(B, -17.5, 7.6, 3.12, 8.4, 5.4, 0.22, I["BL"])
    box(B, -17.5, 5.05, 0.12, 3.0, 0.10, 2.1, I["GL"])
    box(B, -17.5, 5.02, 3.34, 8.0, 0.06, 0.5, I["YL"])

    for sx in (-21.0, 21.0):                                # mâts d'éclairage
        tube(B, [(sx, -6.0, 0.12), (sx, -6.0, 7.4)], [0.10, 0.09], 6, I["C"])
        box(B, sx, -6.0, 7.4, 0.9, 0.45, 0.16, I["DK"])
    return [B.build("Peage", [A, C, W, BL, RD, DK, GL, YL])] + parts


# ============================================================== tour Nabemba
def tour_nabemba():
    CON = material("nabemba_beton", hexc("#7A5B44"), 0.85)
    FIN = material("nabemba_nervures", hexc("#8A6749"), 0.8)
    VIT = material("nabemba_vitrage", hexc("#2A2621"), 0.35)
    TOP = material("nabemba_couronne", hexc("#D9D2C4"), 0.8)
    I = {"CON": 0, "FIN": 1, "VIT": 2, "TOP": 3}
    B = Builder()

    disc_cyl(B, 17.5, 0.0, 5.0, 40, I["CON"], r_top=14.0)   # socle évasé
    disc_cyl(B, 14.0, 5.0, 9.0, 40, I["CON"], r_top=12.6)
    disc_cyl(B, 12.6, 14.0, 82.0, 40, I["VIT"], r_top=12.2)  # fut vitré
    for i in range(28):
        fin(B, 2 * math.pi * i / 28, 12.4, 13.3, 1.5, 14.0, 96.0, I["FIN"])
    for z in range(17, 96, 3):                              # nez de dalle
        disc_cyl(B, 12.62, z, 0.28, 40, I["CON"], r_top=12.62)
    disc_cyl(B, 12.45, 96.0, 2.4, 40, I["TOP"], r_top=11.6)
    disc_cyl(B, 11.6, 98.4, 1.0, 40, I["TOP"], r_top=11.4)
    disc_cyl(B, 8.0, 99.4, 2.0, 24, I["CON"], r_top=7.0)
    tube(B, [(0, 0, 101.4), (0, 0, 112.0)], [0.9, 0.3], 8, I["TOP"])
    box(B, 0, -13.6, 0.0, 12.0, 6.0, 0.35, I["TOP"])        # auvent d'entrée
    for s in (-1, 1):
        box(B, s * 5.2, -10.8, 0.0, 0.5, 0.5, 4.4, I["CON"])
    return [B.build("TourNabemba", [CON, FIN, VIT, TOP])]


# ============================================================ pont à haubans
def pont():
    W = material("pont_blanc", hexc("#E6E4DC"), 0.7)
    D = material("pont_tablier", hexc("#CFCCC2"), 0.8)
    A = material("pont_asphalte", hexc("#3A3A3C"), 0.95)
    C = material("pont_cables", hexc("#EDEBE4"), 0.45)
    I = {"W": 0, "D": 1, "A": 2, "C": 3}
    B = Builder()
    HW, LEN, Z = 6.5, 130.0, 22.0

    box(B, 0, 0, Z, 2 * HW, 2 * LEN, 1.4, I["D"])           # tablier
    box(B, 0, 0, Z - 1.8, 10.5, 2 * LEN - 3.0, 1.8, I["D"])  # caisson
    box(B, 0, 0, Z + 1.4, 2 * HW - 1.2, 2 * LEN - 0.8, 0.12, I["A"])
    for s in (-1, 1):                                       # corniches et garde-corps
        box(B, s * (HW - 0.15), 0, Z + 1.4, 0.30, 2 * LEN, 0.42, I["W"])
        box(B, s * (HW - 0.30), 0, Z + 1.82, 0.12, 2 * LEN, 0.85, I["C"])
        box(B, s * (HW - 0.30), 0, Z + 2.67, 0.16, 2 * LEN, 0.12, I["C"])

    TOP = 68.0
    # Deux pylones en A, chacun forme de jambes jumelles et d'une traverse.
    # Leur position et leur hauteur suivent la silhouette visible sur la photo.
    tower_y = (-48.0, 48.0)
    for cy in tower_y:
        for sx in (-1, 1):
            tube(B, [(sx * 3.0, cy, Z + 1.8), (sx * 2.7, cy, 38.0),
                     (sx * 1.35, cy, TOP)], [1.15, 0.82, 0.48], 8, I["W"])
        box(B, 0, cy, TOP - 1.2, 3.0, 3.1, 1.4, I["W"])
        box(B, 0, cy, TOP + 0.5, 2.2, 2.4, 2.0, I["W"])
        tube(B, [(0, cy, TOP + 2.5), (0, cy, TOP + 9.0)], [0.38, 0.12], 8, I["W"])
        # Haubans eventails dans les deux directions du tablier.
        for direction in (-1, 1):
            for j in range(1, 7):
                anchor_y = cy + direction * (8.0 + j * 9.0)
                if abs(anchor_y) > LEN - 5:
                    continue
                for sx in (-1, 1):
                    tube(B, [(sx * 1.35, cy, TOP - 2.0),
                             (sx * (HW - 0.7), anchor_y, Z + 1.55)],
                         [0.085, 0.085], 5, I["C"])

    for d in (-1, 1):                                       # piles
        for s in (-1, 1):
            box(B, s * 4.6, d * 52, 0.0, 2.6, 2.6, Z, I["D"])
        box(B, 0, d * 52, Z - 1.7, 11.2, 3.6, 1.7, I["D"])
    for d in (-1, 1):                                       # culées
        box(B, 0, d * (LEN + 6), 0.0, 14.0, 12.0, Z + 0.6, I["D"])
    return [B.build("PontCorniche", [W, D, A, C])]


# ================================================================ les agences
def gare(variant):
    if variant == "nzoko":
        wall, band, ink, accent = "#1A4F59", "#103137", "#F2C230", "#1A4F59"
        label = "NZOKO TRANSPORT"
    else:
        wall, band, ink, accent = "#2D9A5B", "#1E7443", "#FFFFFF", "#83CEB9"
        label = "OCEAN DU NORD"
    C = material("agence_beton", hexc("#B9B5AB"), 0.9)
    GL = material("agence_vitre", hexc("#16262B"), 0.08)
    W = material("agence_blanc", hexc("#EDECE6"), 0.6)
    BAN = material("agence_bandeau", hexc(band), 0.6)
    MUR = material("agence_mur", hexc(wall), 0.75)
    ACC = material("agence_accent", hexc(accent), 0.55)
    INK = material("agence_lettres", hexc(ink), 0.5)
    I = {"C": 0, "GL": 1, "W": 2, "BAN": 3, "MUR": 4, "ACC": 5}
    B = Builder()
    parts = []

    box(B, 0, -2, 0, 34, 26, 0.12, I["C"])                  # parvis
    box(B, 0, 6, 0.12, 26, 12, 4.0, I["GL"])                # hall vitré
    for i in range(7):                                      # meneaux
        box(B, -12.9 + i * 4.3, 0.01, 0.12, 0.16, 0.14, 4.0, I["W"])

    # auvent des quais, au-dessus des portes
    box(B, 0, -5.25, 4.20, 26, 10.5, 0.30, I["W"])
    box(B, 0, -10.35, 3.90, 26, 0.30, 0.60, I["ACC"])       # joue avant
    for s in (-1, 1):
        box(B, s * 12.2, -9.6, 0.12, 0.42, 0.42, 4.08, I["ACC"])
        box(B, s * 12.2, -1.0, 0.12, 0.42, 0.42, 4.08, I["ACC"])

    # bandeau de l'enseigne, au-dessus de l'auvent
    box(B, 0, 6, 4.50, 26.2, 12.2, 2.1, I["BAN"])
    parts.append(txt(label, 1.5, 0, -0.34, 5.85, INK))
    parts.append(txt("GARE ROUTIÈRE", 0.42, 0, -0.34, 4.85, INK))

    box(B, 0, 6, 6.60, 26, 12, 2.4, I["MUR"])               # étage
    box(B, 0, 5.95, 7.25, 26.2, 12.2, 1.2, I["GL"])         # fenêtre ruban
    box(B, 0, 6, 9.00, 26.4, 12.4, 0.55, I["ACC"])          # acrotère
    box(B, 0, 6, 9.55, 12, 7, 0.16, I["C"])                 # toiture

    for x in (-13.0, -4.5, 4.5, 13.0):                      # marquage des quais
        box(B, x, -7.6, 0.12, 0.20, 11, 0.02, I["W"])
    for s in (-1, 1):                                       # mâts de drapeau
        tube(B, [(s * 15.0, -13.0, 0.12), (s * 15.0, -13.0, 7.0)], [0.09, 0.08], 6, I["W"])
    return [B.build("Gare_" + variant, [C, GL, W, BAN, MUR, ACC])] + parts


# ==================================================================== exécution
JOBS = [
    ("peage.glb", lambda: peage("N°2 LIFOULA"), (58, -52, 20), (0, 0, 5), 45),
    ("peage_ngamandzambala.glb", lambda: peage("N°5 NGAMANDZAMBALA"), (58, -52, 20), (0, 0, 5), 45),
    ("peage_yie.glb", lambda: peage("N°6 YIE"), (58, -52, 20), (0, 0, 5), 45),
    # Poste générique, à l'entrée et à la sortie de chaque ville sur les routes
    # nationales (le jeu ajoute ceux-là en plus des trois postes nommés).
    ("peage_ville.glb", lambda: peage("PÉAGE"), (58, -52, 20), (0, 0, 5), 45),
    ("tour_nabemba.glb", tour_nabemba, (215, -245, 82), (0, 0, 50), 40),
    ("pont_corniche.glb", pont, (190, -235, 82), (0, 0, 26), 40),
    ("gare_nzoko.glb", lambda: gare("nzoko"), (46, -46, 16), (0, 0, 4.5), 45),
    ("gare_ocean.glb", lambda: gare("ocean"), (46, -46, 16), (0, 0, 4.5), 45),
]
RENDER = {"peage.glb", "tour_nabemba.glb", "pont_corniche.glb", "gare_nzoko.glb", "gare_ocean.glb"}

# Regenerate selected models without overwriting the other assets in this script.
requested = set(argv)
if requested:
    JOBS = [job for job in JOBS if job[0] in requested]

DIMS = {}
for i, (file, fn, cam, tgt, lens) in enumerate(JOBS):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    FONT = None
    if os.path.exists(FONT_PATH):
        try:
            FONT = bpy.data.fonts.load(FONT_PATH)
        except Exception:
            pass
    objs = fn()
    DIMS[file] = (objs[0].dimensions.x, objs[0].dimensions.y, objs[0].dimensions.z)
    export(objs, file, "rn1")
    if file in RENDER:                                      # aperçus, un par modèle
        png = os.path.join(BUILD, file.replace(".glb", ".png"))
        render_preview(png, [(o, tuple(o.location)) for o in objs], cam, tgt,
                       size=(1200, 680), lens=lens)

for f, d in DIMS.items():
    print(f"[dims] {f}: {d[0]:.1f} x {d[1]:.1f} x {d[2]:.1f} m")
