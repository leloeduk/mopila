"""Les deux autocars de ligne du Congo : Nzoko Transport et Ocean du Nord.

Usage :
  blender --background --factory-startup --python tool/blender/make_buses.py

Sortie : assets/models/bus_nzoko.glb, assets/models/bus_ocean.glb
         + build/blender_props/bus_<variante>.png (aperçu)

Conventions de kit.py : mètres, Z-up, l'avant regarde vers -Y (le -Y de Blender
devient le +Z du jeu), pied à z = 0.

Cotes : autocar grand tourisme 12,00 x 2,55 x 3,64 m (King Long / Irizar).
Couleurs : relevées au médian sur les photos de référence.
  Nzoko  caisse #1A4F59, filet #F2C230
  Ocean  caisse #83CEB9, vert #2D9A5B, jaune #F5C542, rouge #C0392B
"""
import bpy
import math
import os
import sys
import time

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import kit  # noqa: E402

C = {
    "nzoko_teal": "#1A4F59",
    "nzoko_accent": "#F2C230",
    "ocean_mint": "#83CEB9",
    "ocean_green": "#2D9A5B",
    "ocean_yellow": "#F5C542",
    "ocean_red": "#C0392B",
    "dark": "#101F24",
    "glass": "#0A1216",
    "chrome": "#B9BEC2",
    "tyre": "#111111",
    "rim": "#9AA0A5",
}

L, W = 12.0, 2.55
Z_FLOOR, Z_SILL, Z_WTOP, Z_ROOF = 0.66, 2.02, 3.04, 3.55
WHEEL_R = 0.545

FONT_PATH = r"C:\Users\LeloEduk\Documents\videos\assets\fonts\Poppins-Bold.ttf"
FONT = None


def srgb(hexstr):
    h = hexstr.lstrip("#")
    out = []
    for i in (0, 2, 4):
        c = int(h[i:i + 2], 16) / 255.0
        out.append(c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4)
    return tuple(out)


def mat(name, hexcol, rough=0.5, metal=0.0, emit=0.0):
    m = bpy.data.materials.get(name)
    if m:
        return m
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]
    col = srgb(hexcol)
    b.inputs["Base Color"].default_value = (*col, 1.0)
    b.inputs["Roughness"].default_value = rough
    b.inputs["Metallic"].default_value = metal
    if emit > 0:
        b.inputs["Emission"].default_value = (*col, 1.0)
        b.inputs["Emission Strength"].default_value = emit
    m.diffuse_color = (*col, 1.0)
    return m


def box(name, sx, sy, sz, x, y, z, material, rot=(0, 0, 0), bevel=0.0, seg=2):
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(x, y, z), rotation=rot)
    ob = bpy.context.object
    ob.name = name
    ob.scale = (sx, sy, sz)
    if bevel > 0:
        b = ob.modifiers.new("bev", "BEVEL")
        b.width = bevel
        b.segments = seg
        b.limit_method = "ANGLE"
    ob.data.materials.append(material)
    return ob


def cyl(name, r, depth, x, y, z, material, rot=(0, 0, 0), v=24):
    bpy.ops.mesh.primitive_cylinder_add(vertices=v, radius=r, depth=depth,
                                        location=(x, y, z), rotation=rot)
    ob = bpy.context.object
    ob.name = name
    ob.data.materials.append(material)
    return ob


def txt(body, size, x, y, z, material, face=-1, mirror=False):
    bpy.ops.object.text_add(location=(x, y, z))
    ob = bpy.context.object
    ob.data.body = body
    if FONT:
        ob.data.font = FONT
    ob.data.align_x = "CENTER"
    ob.data.align_y = "CENTER"
    ob.data.size = size
    ob.data.extrude = 0.008
    ob.data.resolution_u = 2
    ob.rotation_euler = (math.pi / 2 * (-face), 0, 0)
    if mirror:
        ob.scale = (-1, 1, 1)
    bpy.ops.object.convert(target="MESH")
    ob = bpy.context.object
    ob.data.materials.append(material)
    return ob


def build(variant):
    global FONT
    bpy.ops.wm.read_factory_settings(use_empty=True)
    FONT = None
    if os.path.exists(FONT_PATH):
        try:
            FONT = bpy.data.fonts.load(FONT_PATH)
        except Exception as e:
            print("[bus] police ignorée :", e)

    body_col = C["nzoko_teal"] if variant == "nzoko" else C["ocean_mint"]
    m_body = mat("Caisse", body_col, 0.26, 0.25)
    m_glass = mat("Vitrage", C["glass"], 0.05)
    m_tyre = mat("Pneu", C["tyre"], 0.85)
    m_rim = mat("Jante", C["rim"], 0.3, 0.95)
    m_dark = mat("Bas_de_caisse", C["dark"], 0.5)
    m_chrome = mat("Chrome", C["chrome"], 0.18, 1.0)
    m_white = mat("Blanc", "#EFEFEA", 0.4)
    m_lamp = mat("Phare", "#FFF6DF", 0.12, 0.0, emit=6.0)
    m_tail = mat("Feu_arriere", "#D01818", 0.2, 0.0, emit=3.0)
    objs = []

    # ---- caisse
    objs.append(box("Caisse", L, W, Z_ROOF - Z_FLOOR, 0, 0,
                    (Z_ROOF + Z_FLOOR) / 2, m_body, bevel=0.10, seg=3))
    objs.append(box("Pavillon", 11.5, 2.36, 0.30, -0.15, 0, Z_ROOF - 0.06,
                    m_body, bevel=0.13, seg=2))
    objs.append(box("Clim", 1.9, 1.45, 0.14, -2.3, 0, 3.70,
                    mat("Clim", "#DDE1E4", 0.6), bevel=0.04))
    objs.append(box("Ventilation", 1.2, 0.9, 0.08, 2.6, 0, 3.66,
                    mat("Ventile", "#C8CCCE", 0.7), bevel=0.02))
    objs.append(box("Jupe", 11.5, W - 0.05, 0.26, 0, 0, Z_FLOOR - 0.06,
                    m_dark, bevel=0.04))

    # ---- vitrage latéral
    GY = W / 2 - 0.012
    band_h = Z_WTOP - Z_SILL
    band_z = (Z_WTOP + Z_SILL) / 2
    objs.append(box("Bandeau_G", 10.6, 0.075, band_h, -0.25, GY, band_z, m_glass))
    objs.append(box("Bandeau_D", 10.6, 0.075, band_h, -0.25, -GY, band_z, m_glass))
    for i in range(7):
        xx = -5.35 + i * 1.72
        for sy in (1, -1):
            objs.append(box("Montant_%d_%d" % (i, sy), 0.17, 0.10, band_h, xx,
                            sy * GY, band_z, m_body))

    # ---- face avant (vers +X ici, retournée en -Y à l'export)
    objs.append(box("Pare_brise", 0.30, 2.26, 1.32, 5.86, 0, 2.55, m_glass,
                    bevel=0.04))
    for sy in (1, -1):
        objs.append(box("Montant_A_%d" % sy, 0.17, 0.15, 1.36, 6.00,
                        sy * 1.20, 2.55, m_body))
    objs.append(box("Bandeau_dest", 0.10, 1.80, 0.28, 6.01, 0, 3.30, m_dark,
                    bevel=0.02))
    objs.append(box("Bouclier", 0.22, W - 0.02, 0.52, 5.96, 0, 0.82, m_dark,
                    bevel=0.06))
    objs.append(box("Calandre", 0.10, 1.90, 0.34, 6.02, 0, 1.42, m_chrome,
                    bevel=0.03))
    for sy in (1, -1):
        objs.append(box("Phare_%d" % sy, 0.10, 0.54, 0.20, 6.03, sy * 0.84,
                        1.14, m_lamp, bevel=0.03))
        objs.append(box("Antibrouillard_%d" % sy, 0.09, 0.22, 0.14, 6.04,
                        sy * 1.02, 0.80, m_lamp))
        objs.append(box("Bras_retro_%d" % sy, 0.30, 0.06, 0.06, 5.72,
                        sy * (W / 2 + 0.10), 2.92, m_dark))
        objs.append(box("Retro_%d" % sy, 0.12, 0.24, 0.46, 5.74,
                        sy * (W / 2 + 0.24), 2.80, m_dark, bevel=0.03))

    # ---- face arrière
    objs.append(box("Vitre_arriere", 0.10, 2.05, 0.86, -6.00, 0, 2.55, m_glass,
                    bevel=0.03))
    objs.append(box("Grille_moteur", 0.08, 1.85, 0.62, -6.01, 0, 1.25, m_dark,
                    bevel=0.03))
    for sy in (1, -1):
        objs.append(box("Feu_ar_%d" % sy, 0.08, 0.30, 0.44, -6.02, sy * 1.00,
                        1.05, m_tail, bevel=0.02))

    # ---- porte
    objs.append(box("Porte", 0.95, 0.07, 1.55, 4.45, -GY - 0.03, 1.60, m_glass))
    objs.append(box("Poignee", 0.30, 0.05, 0.05, 4.05, -GY - 0.07, 1.35,
                    m_chrome))

    # ---- roues
    # Two close rear axles, as on the three-axle coaches in the references.
    for (ax, wd) in ((4.32, 0.34), (-3.20, 0.58), (-4.15, 0.58)):
        for sy in (1, -1):
            objs.append(cyl("Pneu", WHEEL_R, wd, ax, sy * 1.10, WHEEL_R, m_tyre,
                            rot=(math.pi / 2, 0, 0), v=20))
            objs.append(cyl("Jante", 0.31, wd + 0.005, ax, sy * 1.10, WHEEL_R,
                            m_rim, rot=(math.pi / 2, 0, 0), v=16))
            objs.append(cyl("Moyeu", 0.11, wd + 0.02, ax, sy * 1.10, WHEEL_R,
                            m_chrome, rot=(math.pi / 2, 0, 0), v=10))

    # ---- soutes
    for i, xx in enumerate((-4.4, -1.2, 2.0)):
        for sy in (1, -1):
            objs.append(box("Soute_%d_%d" % (i, sy), 2.6, 0.05, 0.42, xx,
                            sy * (W / 2 - 0.01), 1.02, m_dark))

    # ---- livrée
    S = W / 2 - 0.005
    if variant == "nzoko":
        m_yel = mat("Nzoko_jaune", C["nzoko_accent"], 0.38)
        for sign in (-1, 1):
            yy = sign * (S + 0.01)
            mir = (sign > 0)
            objs.append(txt("NZOKO", 0.60, -2.9, yy, 1.66, m_white,
                            face=sign, mirror=mir))
            objs.append(txt("TRANSPORT", 0.19, -2.9, yy, 1.30, m_yel,
                            face=sign, mirror=mir))
            objs.append(box("Filet_%d" % sign, 10.4, 0.03, 0.055, -0.3, yy,
                            1.86, m_yel))
            # Broader yellow coach livery visible below the windows, kept
            # abstract where the supplied photo does not resolve the emblem.
            objs.append(box("Motif_Nzoko_%d" % sign, 1.35, 0.035, 0.42,
                            0.35, yy, 1.49, m_yel,
                            rot=(0, math.radians(-18), 0)))
    else:
        m_g = mat("Ocean_vert", C["ocean_green"], 0.3)
        m_y = mat("Ocean_jaune", C["ocean_yellow"], 0.38)
        m_r = mat("Ocean_rouge", C["ocean_red"], 0.38)
        for sign in (-1, 1):
            yy = sign * (S + 0.01)
            mir = (sign > 0)
            objs.append(txt("OCEAN", 0.55, -4.0, yy, 1.70, m_g, face=sign,
                            mirror=mir))
            objs.append(txt("DU", 0.55, -0.85, yy, 1.70, m_y, face=sign,
                            mirror=mir))
            objs.append(txt("NORD", 0.55, 1.25, yy, 1.70, m_r, face=sign,
                            mirror=mir))
            objs.append(box("V_a_%d" % sign, 3.2, 0.03, 0.24, -4.65, yy, 2.55,
                            m_g, rot=(0, math.radians(-15), 0)))
            objs.append(box("V_b_%d" % sign, 3.2, 0.03, 0.24, -4.65, yy, 1.72,
                            m_g, rot=(0, math.radians(15), 0)))
            objs.append(box("Bande_%d" % sign, 11.0, 0.03, 0.14, 0, yy, 0.86,
                            m_g))
    return objs


def finish(objs, name):
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    # convert applique les modificateurs (biseaux) : join les perdrait
    bpy.ops.object.convert(target="MESH")
    bpy.ops.object.join()
    ob = bpy.context.object
    ob.name = name
    # l'avant est construit vers +X : demi-tour pour le mettre vers -Y (convention kit.py)
    ob.rotation_euler = (0, 0, math.radians(-90))
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    kit.recenter(ob)
    # recenter() moves the mesh, not the object: the joined object kept the
    # height of its first part (2.1 m), and the bus floated above the road.
    ob.location = (0, 0, 0)
    return ob


t0 = time.time()
out = []
for variant in ("nzoko", "ocean"):
    ob = finish(build(variant), "Bus_" + variant)
    dims = ob.dimensions
    tris = sum(len(p.vertices) - 2 for p in ob.data.polygons)
    print("[bus] %s : %.2f x %.2f x %.2f m, %d tris, %d matières"
          % (variant, dims.x, dims.y, dims.z, tris, len(ob.data.materials)))
    kit.export([ob], "bus_%s.glb" % variant, tag="bus")
    kit.render_preview(os.path.join(kit.BUILD, "bus_%s.png" % variant),
                       [(ob, (0, 0, 0))], (16.0, -19.0, 4.2), (0, 0, 1.8),
                       size=(1100, 620), lens=52)
    out.append((variant, ob))

print("[bus] terminé en %.1f s" % (time.time() - t0))
