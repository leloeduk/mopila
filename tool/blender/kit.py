"""Outils communs aux scripts Blender de Mopila (make_props.py, make_city_models.py).

Unités : mètres. Blender Z-up ; l'export glTF passe en Y-up, et le -Y de Blender devient le
+Z du jeu : l'avant d'un modèle (façade, nez d'un véhicule) regarde donc vers -Y ici.
"""
import bpy, math, os, random

ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
MODELS = os.path.join(ROOT, "assets", "models")
TEXTURES = os.path.join(ROOT, "assets", "textures")
BUILD = os.path.join(ROOT, "build", "blender_props")      # images intermédiaires (non livrées)
os.makedirs(BUILD, exist_ok=True)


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
        emission = b.inputs.get("Emission Color") or b.inputs.get("Emission")
        if emission is not None:
            emission.default_value = (*emit, 1)
        strength = b.inputs.get("Emission Strength")
        if strength is not None:
            strength.default_value = 1.0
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
        self.v.append(tuple(p))
        return len(self.v) - 1

    def face(self, idx, uvs, mat, both=False):
        self.f.append(tuple(idx)); self.uv.append(list(uvs)); self.mi.append(mat)
        if both:                                  # verso, sommets à part
            back = [self.vert(self.v[i]) for i in reversed(idx)]
            self.f.append(tuple(back)); self.uv.append(list(reversed(uvs))); self.mi.append(mat)

    def quad(self, a, b, c, d, mat, uv=((0, 0), (1, 0), (1, 1), (0, 1))):
        """Quadrilatère a b c d (sens trigo vu de l'extérieur)."""
        self.face([self.vert(a), self.vert(b), self.vert(c), self.vert(d)], uv, mat)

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
        me.validate()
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


def box(B, cx, cy, z0, sx, sy, sz, mat, top_scale=1.0, bottom=False):
    """Pavé (ou tronc de pyramide si top_scale < 1) posé sur z0."""
    hx, hy = sx / 2, sy / 2
    tx, ty = hx * top_scale, hy * top_scale
    b = [B.vert((cx + x, cy + y, z0)) for x, y in ((-hx, -hy), (hx, -hy), (hx, hy), (-hx, hy))]
    t = [B.vert((cx + x, cy + y, z0 + sz)) for x, y in ((-tx, -ty), (tx, -ty), (tx, ty), (-tx, ty))]
    for i in range(4):
        j = (i + 1) % 4
        B.face((b[i], b[j], t[j], t[i]), ((0, 0), (1, 0), (1, 1), (0, 1)), mat)
    B.face(tuple(t), ((0, 0), (1, 0), (1, 1), (0, 1)), mat)
    if bottom:
        B.face(tuple(reversed(b)), ((0, 0), (1, 0), (1, 1), (0, 1)), mat)


def disc_cyl(B, r, z0, h, sides, mat, r_top=None, cx=0.0, cy=0.0):
    r_top = r if r_top is None else r_top
    bot = [B.vert((cx + r * math.cos(2 * math.pi * s / sides), cy + r * math.sin(2 * math.pi * s / sides), z0))
           for s in range(sides)]
    top = [B.vert((cx + r_top * math.cos(2 * math.pi * s / sides), cy + r_top * math.sin(2 * math.pi * s / sides), z0 + h))
           for s in range(sides)]
    for s in range(sides):
        t = (s + 1) % sides
        B.face((bot[s], bot[t], top[t], top[s]), ((s / sides, 0), ((s + 1) / sides, 0), ((s + 1) / sides, 1), (s / sides, 1)), mat)
    B.face(tuple(top), [(0.5 + 0.5 * math.cos(2 * math.pi * s / sides), 0.5 + 0.5 * math.sin(2 * math.pi * s / sides))
                        for s in range(sides)], mat)


def wheel(B, cx, cy, r, w, mat_tyre, mat_rim, sides=14):
    """Roue d'axe X (le long de la largeur du véhicule), posée au sol (z = 0)."""
    ring0 = [B.vert((cx - w / 2, cy + r * math.cos(2 * math.pi * s / sides), r + r * math.sin(2 * math.pi * s / sides)))
             for s in range(sides)]
    ring1 = [B.vert((cx + w / 2, cy + r * math.cos(2 * math.pi * s / sides), r + r * math.sin(2 * math.pi * s / sides)))
             for s in range(sides)]
    for s in range(sides):
        t = (s + 1) % sides
        B.face((ring0[s], ring1[s], ring1[t], ring0[t]), ((0, 0), (1, 0), (1, 1), (0, 1)), mat_tyre)
    # flancs noirs, jante plus petite légèrement en saillie de chaque côté
    B.face(tuple(reversed(ring0)), [(0.5, 0.5)] * sides, mat_tyre)
    B.face(tuple(ring1), [(0.5, 0.5)] * sides, mat_tyre)
    rr = r * 0.58
    for x, rev in ((cx - w / 2 - 0.004, True), (cx + w / 2 + 0.004, False)):
        rim = [B.vert((x, cy + rr * math.cos(2 * math.pi * s / sides), r + rr * math.sin(2 * math.pi * s / sides)))
               for s in range(sides)]
        B.face(tuple(reversed(rim)) if rev else tuple(rim), [(0.5, 0.5)] * sides, mat_rim)


def sphere(B, c, r, mat, seg=10, rings=6, sz=1.0):
    """Sphère UV (aplatie en z si sz < 1)."""
    pts = []
    for i in range(rings + 1):
        th = math.pi * i / rings
        row = []
        for j in range(seg):
            ph = 2 * math.pi * j / seg
            row.append(B.vert((c[0] + r * math.sin(th) * math.cos(ph), c[1] + r * math.sin(th) * math.sin(ph),
                               c[2] - r * sz * math.cos(th))))
        pts.append(row)
    for i in range(rings):
        for j in range(seg):
            k = (j + 1) % seg
            if i == 0:
                B.face((pts[0][j], pts[1][k], pts[1][j]), ((0, 0), (1, 1), (0, 1)), mat)
            elif i == rings - 1:
                B.face((pts[i][j], pts[i][k], pts[i + 1][j]), ((0, 0), (1, 0), (0, 1)), mat)
            else:
                B.face((pts[i][j], pts[i][k], pts[i + 1][k], pts[i + 1][j]), ((0, 0), (1, 0), (1, 1), (0, 1)), mat)


def prism(B, ring, z0, z1, mat, roof_mat=None, u_m=1.0, v_m=1.0, v0=0.0):
    """Murs d'un polygone ring (sens trigo, vu du dessus) de z0 à z1, UV en mètres
    (u = longueur / u_m le long du pourtour, v = hauteur / v_m), plus le toit plat."""
    n = len(ring)
    acc = 0.0
    for i in range(n):
        p, q = ring[i], ring[(i + 1) % n]
        ln = math.dist(p, q)
        if ln < 1e-4:
            continue
        u0, u1 = acc / u_m, (acc + ln) / u_m
        B.quad((p[0], p[1], z0), (q[0], q[1], z0), (q[0], q[1], z1), (p[0], p[1], z1), mat,
               ((u0, v0 + z0 / v_m), (u1, v0 + z0 / v_m), (u1, v0 + z1 / v_m), (u0, v0 + z1 / v_m)))
        acc += ln
    if roof_mat is not None:
        idx = [B.vert((p[0], p[1], z1)) for p in ring]
        B.face(idx, [(p[0] / 4, p[1] / 4) for p in ring], roof_mat)


def rect(cx, cy, sx, sy):
    """Rectangle en sens trigo."""
    return [(cx - sx / 2, cy - sy / 2), (cx + sx / 2, cy - sy / 2), (cx + sx / 2, cy + sy / 2), (cx - sx / 2, cy + sy / 2)]


def recenter(ob):
    """Centre le maillage en x et y, pied à z = 0. Renvoie (largeur x, profondeur y, hauteur)."""
    import mathutils
    me = ob.data
    xs = [v.co.x for v in me.vertices]; ys = [v.co.y for v in me.vertices]; zs = [v.co.z for v in me.vertices]
    me.transform(mathutils.Matrix.Translation((-(min(xs) + max(xs)) / 2, -(min(ys) + max(ys)) / 2, -min(zs))))
    me.update()
    return (max(xs) - min(xs), max(ys) - min(ys), max(zs) - min(zs))


def export(objs, name, tag="props"):
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    path = os.path.join(MODELS, name)
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True,
                              export_yup=True, export_apply=True)
    print(f"[{tag}] {name}: {os.path.getsize(path) / 1024:.0f} Ko")


def render_preview(path, objs_at, cam_loc, cam_target, size=(1400, 800), lens=35):
    """Aperçu Cycles CPU (EEVEE plante sur ce PC). objs_at : [(objet, (x, y, z))]."""
    import mathutils
    for ob, loc in objs_at:
        ob.location = loc
    sc = bpy.context.scene
    if "sol" not in bpy.data.objects:
        ground = bpy.data.meshes.new("sol")
        ground.from_pydata([(-300, -300, 0), (300, -300, 0), (300, 300, 0), (-300, 300, 0)], [], [(0, 1, 2, 3)])
        ground.materials.append(material("sol", (0.55, 0.5, 0.42), 0.95))
        sc.collection.objects.link(bpy.data.objects.new("sol", ground))
        w = bpy.data.worlds.new("ciel"); sc.world = w
        try:
            w.use_nodes = True
        except Exception:
            pass
        bg = next(n for n in w.node_tree.nodes if n.type == "BACKGROUND")
        bg.inputs["Color"].default_value = (0.55, 0.7, 0.95, 1)
        sun = bpy.data.objects.new("soleil", bpy.data.lights.new("soleil", "SUN"))
        sun.data.energy = 4; sun.rotation_euler = (math.radians(45), 0, math.radians(-35))
        sc.collection.objects.link(sun)
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    cam.data.lens = lens
    cam.location = cam_loc
    cam.rotation_euler = (mathutils.Vector(cam_target) - cam.location).to_track_quat("-Z", "Y").to_euler()
    sc.collection.objects.link(cam); sc.camera = cam
    sc.render.engine = "CYCLES"; sc.cycles.device = "CPU"; sc.cycles.samples = 24
    sc.cycles.use_denoising = True
    sc.render.resolution_x, sc.render.resolution_y = size
    sc.render.filepath = path
    bpy.ops.render.render(write_still=True)
    print("[aperçu]", path)
