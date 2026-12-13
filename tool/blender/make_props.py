"""Décors de Pointe-Noire fabriqués dans Blender, d'après les photos du centre-ville.

  - assets/models/palmier.glb        cocotier (tronc courbé, 10 palmes découpées, noix de coco)
  - assets/models/lampadaire.glb     lampadaire double crosse (boulevard Charles de Gaulle)
  - assets/models/obelisque.glb      obélisque noir à étages du rond-point de la gare CFCO
  - assets/textures/bordure_rouge_blanc.png   bordure de trottoir rouge et blanche (1 m par bloc)

Usage (depuis la racine du projet) :
  blender --background --factory-startup --python tool/blender/make_props.py [-- APERCU.png]

Unités : mètres. Blender Z-up ; l'export glTF passe en Y-up. Chaque modèle a son pied à
l'origine. Le lampadaire a ses deux crosses le long de X (le jeu tourne son +Z le long de la
route, les crosses passent donc au-dessus de la chaussée et du trottoir).

Création originale du projet Mopila (aucune source extérieure).
"""
import bpy, bmesh, math, os, random, sys

ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
MODELS = os.path.join(ROOT, "assets", "models")
TEXTURES = os.path.join(ROOT, "assets", "textures")
BUILD = os.path.join(ROOT, "build", "blender_props")      # images intermédiaires (non livrées)
os.makedirs(BUILD, exist_ok=True)
argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
PREVIEW = argv[0] if argv else None

bpy.ops.wm.read_factory_settings(use_empty=True)
rng = random.Random(7)


# ------------------------------------------------------------------ outils
def image(name, w, h, fill, path, alpha=False, non_color=False):
    """Image calculée pixel par pixel : fill(u, v) -> (r, g, b, a), u et v dans [0, 1)."""
    img = bpy.data.images.new(name, w, h, alpha=alpha)
    if non_color:
        img.colorspace_settings.name = "Non-Color"
    px = []
    for y in range(h):
        v = (y + 0.5) / h
        for x in range(w):
            px.extend(fill((x + 0.5) / w, v))
    img.pixels = px
    img.filepath_raw = path
    img.file_format = "PNG"
    img.save()
    return img


def material(name, color, rough=0.8, metal=0.0, tex=None, alpha_tex=False, emit=None):
    m = bpy.data.materials.new(name)
    try:
        m.use_nodes = True
    except Exception:
        pass
    nt = m.node_tree
    b = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
    b.inputs["Base Color"].default_value = (*color, 1)
    b.inputs["Roughness"].default_value = rough
    b.inputs["Metallic"].default_value = metal
    if emit:
        b.inputs["Emission Color"].default_value = (*emit, 1)
        b.inputs["Emission Strength"].default_value = 1.0
    if tex:
        t = nt.nodes.new("ShaderNodeTexImage")
        t.image = tex
        nt.links.new(t.outputs["Color"], b.inputs["Base Color"])
        if alpha_tex:
            # Découpe : Alpha -> Math(Round) = alphaMode MASK à l'export glTF.
            r = nt.nodes.new("ShaderNodeMath")
            r.operation = "ROUND"
            nt.links.new(t.outputs["Alpha"], r.inputs[0])
            nt.links.new(r.outputs[0], b.inputs["Alpha"])
    if alpha_tex:
        for attr, val in (("surface_render_method", "DITHERED"), ("blend_method", "CLIP")):
            try:
                setattr(m, attr, val)
            except Exception:
                pass
        m.use_backface_culling = False
    return m


class Builder:
    """Accumule sommets, faces, UV et matériaux, puis crée un seul objet."""

    def __init__(self):
        self.v, self.f, self.uv, self.mi = [], [], [], []

    def vert(self, p):
        self.v.append(p)
        return len(self.v) - 1

    def face(self, idx, uvs, mat, both=False):
        self.f.append(tuple(idx)); self.uv.append(list(uvs)); self.mi.append(mat)
        if both:                                  # verso (palmes vues de dessous), sommets à part
            back = [self.vert(self.v[i]) for i in reversed(idx)]
            self.f.append(tuple(back)); self.uv.append(list(reversed(uvs))); self.mi.append(mat)

    def build(self, name, mats, smooth=False):
        me = bpy.data.meshes.new(name)
        me.from_pydata(self.v, [], self.f)
        for m in mats:
            me.materials.append(m)
        lay = me.uv_layers.new(name="UVMap")
        for p in me.polygons:
            p.material_index = self.mi[p.index]
            p.use_smooth = smooth
            for k, li in enumerate(range(p.loop_start, p.loop_start + p.loop_total)):
                lay.data[li].uv = self.uv[p.index][k]
        me.update()
        ob = bpy.data.objects.new(name, me)
        bpy.context.scene.collection.objects.link(ob)
        return ob


def tube(B, path, radii, sides, mat, cap=True, v_scale=1.0):
    """Tube le long de path (liste de points 3D) avec un rayon par point."""
    rings = []
    for i, (p, r) in enumerate(zip(path, radii)):
        a = path[min(i + 1, len(path) - 1)]; b = path[max(i - 1, 0)]
        d = [a[k] - b[k] for k in range(3)]
        ln = math.sqrt(sum(c * c for c in d)) or 1
        d = [c / ln for c in d]
        ref = (1, 0, 0) if abs(d[0]) < 0.9 else (0, 1, 0)
        n1 = [d[1] * ref[2] - d[2] * ref[1], d[2] * ref[0] - d[0] * ref[2], d[0] * ref[1] - d[1] * ref[0]]
        l1 = math.sqrt(sum(c * c for c in n1)); n1 = [c / l1 for c in n1]
        n2 = [d[1] * n1[2] - d[2] * n1[1], d[2] * n1[0] - d[0] * n1[2], d[0] * n1[1] - d[1] * n1[0]]
        ring = []
        for s in range(sides + 1):
            t = 2 * math.pi * s / sides
            ring.append(B.vert(tuple(p[k] + r * (math.cos(t) * n1[k] + math.sin(t) * n2[k]) for k in range(3))))
        rings.append(ring)
    acc = 0.0
    for i in range(len(rings) - 1):
        seg = math.dist(path[i], path[i + 1])
        for s in range(sides):
            u0, u1 = s / sides, (s + 1) / sides
            B.face((rings[i][s], rings[i][s + 1], rings[i + 1][s + 1], rings[i + 1][s]),
                   ((u0, acc), (u1, acc), (u1, acc + seg * v_scale), (u0, acc + seg * v_scale)), mat)
        acc += seg * v_scale
    if cap:
        top = path[-1]
        c = B.vert(top)
        for s in range(sides):
            B.face((rings[-1][s], rings[-1][s + 1], c), ((0, 0), (1, 0), (0.5, 1)), mat)


def box(B, cx, cy, z0, sx, sy, sz, mat, top_scale=1.0):
    """Pavé (ou tronc de pyramide si top_scale < 1) posé sur z0."""
    hx, hy = sx / 2, sy / 2
    tx, ty = hx * top_scale, hy * top_scale
    b = [B.vert((cx + x, cy + y, z0)) for x, y in ((-hx, -hy), (hx, -hy), (hx, hy), (-hx, hy))]
    t = [B.vert((cx + x, cy + y, z0 + sz)) for x, y in ((-tx, -ty), (tx, -ty), (tx, ty), (-tx, ty))]
    for i in range(4):
        j = (i + 1) % 4
        B.face((b[i], b[j], t[j], t[i]), ((0, 0), (1, 0), (1, 1), (0, 1)), mat)
    B.face(tuple(t), ((0, 0), (1, 0), (1, 1), (0, 1)), mat)


def disc_cyl(B, r, z0, h, sides, mat, r_top=None):
    r_top = r if r_top is None else r_top
    bot = [B.vert((r * math.cos(2 * math.pi * s / sides), r * math.sin(2 * math.pi * s / sides), z0)) for s in range(sides)]
    top = [B.vert((r_top * math.cos(2 * math.pi * s / sides), r_top * math.sin(2 * math.pi * s / sides), z0 + h))
           for s in range(sides)]
    for s in range(sides):
        t = (s + 1) % sides
        B.face((bot[s], bot[t], top[t], top[s]), ((s / sides, 0), ((s + 1) / sides, 0), ((s + 1) / sides, 1), (s / sides, 1)), mat)
    B.face(tuple(top), [(0.5 + 0.5 * math.cos(2 * math.pi * s / sides), 0.5 + 0.5 * math.sin(2 * math.pi * s / sides))
                        for s in range(sides)], mat)


def export(objs, name):
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    path = os.path.join(MODELS, name)
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True,
                              export_yup=True, export_apply=True)
    print(f"[props] {name}: {os.path.getsize(path) / 1024:.0f} Ko")


# ------------------------------------------------------------------ textures
def frond_fill(u, v):
    """Palme vue de dessus : u en travers (0..1), v le long (0 = base, 1 = pointe)."""
    a = abs(u - 0.5) * 2                                   # 0 sur la nervure, 1 au bord
    width = math.sin(math.pi * min(1.0, v * 1.08)) ** 0.7 * (1 - 0.25 * v)
    if a < 0.035:                                          # nervure centrale
        return (0.36, 0.33, 0.16, 1)
    if v < 0.06 or a > width:
        return (0, 0, 0, 0)
    phase = (v * 30 + a * 2.2) % 1.0                       # folioles en biais vers la pointe
    if phase > 0.8:
        return (0, 0, 0, 0)
    k = 0.75 + 0.25 * (1 - a) + (0.06 if phase < 0.12 else 0)
    dry = max(0.0, (a - 0.75) * 1.6)                       # bouts un peu jaunis
    return (min(1, (0.12 + 0.25 * dry) * k), min(1, (0.30 + 0.08 * dry) * k), 0.07 * k, 1)


frond_img = image("palme", 128, 256, frond_fill, os.path.join(BUILD, "palme.png"), alpha=True)


def curb_fill(u, v):
    """2 m de bordure : un bloc rouge, un bloc blanc, joints sombres, arête haute éclaircie."""
    joint = (u % 0.5) < 0.012
    red = u < 0.5
    c = (0.70, 0.09, 0.08) if red else (0.93, 0.92, 0.88)
    if joint:
        c = (0.25, 0.24, 0.22)
    if v > 0.82:
        c = tuple(min(1, x * 1.08) for x in c)
    n = rng.uniform(-0.025, 0.025)
    return (c[0] + n, c[1] + n, c[2] + n, 1)


image("bordure_rouge_blanc", 256, 32, curb_fill, os.path.join(TEXTURES, "bordure_rouge_blanc.png"))
print("[props] bordure_rouge_blanc.png")

# ------------------------------------------------------------------ cocotier
M_TRUNK = material("palmier_tronc", (0.42, 0.36, 0.28), 0.95)
M_FROND = material("palmier_palme", (1, 1, 1), 0.75, tex=frond_img, alpha_tex=True)
M_NUT = material("palmier_coco", (0.30, 0.22, 0.10), 0.7)

B = Builder()
H = 9.0
lean = 0.9
path, radii = [], []
for i in range(15):
    t = i / 14
    path.append((lean * t * t, 0.0, H * t))
    bump = 0.012 if i % 2 else 0.0                         # anneaux du stipe
    radii.append(0.21 - 0.06 * t + bump)
tube(B, path, radii, 8, 0, cap=True, v_scale=0.5)
top = path[-1]
NF = 13
for f in range(NF):
    yaw = 2 * math.pi * f / NF + rng.uniform(-0.15, 0.15)
    L = rng.uniform(4.0, 4.8)
    rise = rng.uniform(0.8, 1.6) if f % 3 == 0 else rng.uniform(-0.3, 0.7)
    W = 1.05
    cy, sy = math.cos(yaw), math.sin(yaw)
    segs = 6
    row = []
    for s in range(segs + 1):
        t = s / segs
        d = L * t
        z = top[2] + rise * math.sin(math.pi * t * 0.8) - 2.2 * t * t
        cx_, cy_ = top[0] + d * cy, top[1] + d * sy
        px, py = -sy * W, cy * W                            # travers de la palme
        fold = 0.18 * W * (1 - t)                           # pli en V
        row.append((B.vert((cx_ - px, cy_ - py, z - fold)), B.vert((cx_, cy_, z)), B.vert((cx_ + px, cy_ + py, z - fold)), t))
    for s in range(segs):
        (l0, c0, r0, t0), (l1, c1, r1, t1) = row[s], row[s + 1]
        B.face((l0, c0, c1, l1), ((0, t0), (0.5, t0), (0.5, t1), (0, t1)), 1, both=True)
        B.face((c0, r0, r1, c1), ((0.5, t0), (1, t0), (1, t1), (0.5, t1)), 1, both=True)
for k in range(5):                                         # grappe de noix sous les palmes
    a = 2 * math.pi * k / 5
    c = (top[0] + 0.28 * math.cos(a), top[1] + 0.28 * math.sin(a), top[2] - 0.35 - 0.1 * (k % 2))
    pts = [(c[0], c[1], c[2] - 0.13), (c[0], c[1], c[2]), (c[0], c[1], c[2] + 0.13)]
    tube(B, pts, [0.02, 0.13, 0.02], 6, 2, cap=False)
palm = B.build("palmier", [M_TRUNK, M_FROND, M_NUT])
export([palm], "palmier.glb")

# ------------------------------------------------------------------ lampadaire double crosse
M_POLE = material("lampadaire_mat", (0.10, 0.11, 0.12), 0.45, 0.8)
M_HEAD = material("lampadaire_tete", (0.16, 0.17, 0.18), 0.4, 0.7)
M_LED = material("lampadaire_led", (0.95, 0.95, 0.9), 0.3, emit=(0.0, 0.0, 0.0))
M_BASE = material("lampadaire_socle", (0.58, 0.57, 0.54), 0.9)

B = Builder()
disc_cyl(B, 0.32, 0.0, 0.55, 12, 3, r_top=0.26)            # socle béton
PH = 9.5
tube(B, [(0, 0, 0.5), (0, 0, PH * 0.5), (0, 0, PH)], [0.13, 0.10, 0.075], 10, 0)
for side in (-1, 1):
    arm = []
    for i in range(9):
        t = i / 8
        arm.append((side * 1.9 * t, 0.0, PH - 0.4 + 0.75 * math.sin(math.pi * t * 0.6)))
    tube(B, arm, [0.06 - 0.02 * i / 8 for i in range(9)], 8, 0, cap=False)
    hx = side * 2.25
    hz = arm[-1][2] - 0.05
    box(B, hx, 0.0, hz - 0.06, 0.85, 0.34, 0.14, 1)         # tête LED
    box(B, hx, 0.0, hz - 0.075, 0.7, 0.24, 0.02, 2)        # verre (dessous)
lamp = B.build("lampadaire", [M_POLE, M_HEAD, M_LED, M_BASE])
export([lamp], "lampadaire.glb")

# ------------------------------------------------------------------ obélisque du rond-point de la gare
M_BLACK = material("obelisque_noir", (0.035, 0.035, 0.04), 0.35, 0.1)
M_STONE = material("obelisque_pierre", (0.72, 0.70, 0.66), 0.85)
M_WATER = material("obelisque_eau", (0.05, 0.22, 0.30), 0.05)

B = Builder()
disc_cyl(B, 4.6, 0.0, 0.45, 40, 1)                          # margelle du bassin
disc_cyl(B, 4.25, 0.45, 0.02, 40, 2)                        # plan d'eau dans la margelle
disc_cyl(B, 2.2, 0.0, 0.7, 28, 1)                           # emmarchement
disc_cyl(B, 1.75, 0.7, 0.35, 24, 0)
box(B, 0, 0, 1.05, 2.3, 2.3, 1.6, 0)                        # piédestal
box(B, 0, 0, 2.65, 2.6, 2.6, 0.18, 0)                       # corniche
z, s = 2.83, 1.7
for tier in range(6):                                       # fût à étages
    h = 2.1 - tier * 0.12
    box(B, 0, 0, z, s, s, h, 0, top_scale=0.9)
    z += h
    s *= 0.9
    box(B, 0, 0, z, s * 1.22, s * 1.22, 0.16, 0)            # bague entre deux étages
    z += 0.16
box(B, 0, 0, z, s, s, 1.6, 0, top_scale=0.02)               # pyramidion
obel = B.build("obelisque", [M_BLACK, M_STONE, M_WATER])
export([obel], "obelisque.glb")
print(f"[props] obélisque : {z + 1.6:.1f} m de haut")

# ------------------------------------------------------------------ aperçu (facultatif)
if PREVIEW:
    import mathutils
    palm.location = (-6, 0, 0)
    lamp.location = (0, 0, 0)
    obel.location = (9, 2, 0)
    sc = bpy.context.scene
    ground = bpy.data.meshes.new("sol")
    ground.from_pydata([(-30, -30, 0), (30, -30, 0), (30, 30, 0), (-30, 30, 0)], [], [(0, 1, 2, 3)])
    ground.materials.append(material("sol", (0.62, 0.52, 0.38), 0.95))
    sc.collection.objects.link(bpy.data.objects.new("sol", ground))
    w = bpy.data.worlds.new("ciel"); sc.world = w
    try:
        w.use_nodes = True
    except Exception:
        pass
    bg = next(n for n in w.node_tree.nodes if n.type == "BACKGROUND")
    bg.inputs["Color"].default_value = (0.55, 0.7, 0.95, 1)
    sun = bpy.data.objects.new("soleil", bpy.data.lights.new("soleil", "SUN"))
    sun.data.energy = 4; sun.rotation_euler = (math.radians(45), 0, math.radians(30))
    sc.collection.objects.link(sun)
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    cam.data.lens = 35
    cam.location = (1.5, -30, 9)
    cam.rotation_euler = (mathutils.Vector((1.5, 0, 6.5)) - cam.location).to_track_quat("-Z", "Y").to_euler()
    sc.collection.objects.link(cam); sc.camera = cam
    sc.render.engine = "CYCLES"; sc.cycles.device = "CPU"; sc.cycles.samples = 32
    sc.cycles.use_denoising = True
    sc.render.resolution_x, sc.render.resolution_y = 1400, 800
    sc.render.filepath = PREVIEW
    bpy.ops.render.render(write_still=True)
    print("[props] aperçu", PREVIEW)
