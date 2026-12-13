"""Génère le centre-ville de Pointe-Noire depuis OpenStreetMap et l'exporte en .glb.

Usage :
  blender --background --factory-startup --python build_city.py

Entrée  : data/osm.json (Overpass, "out geom")
Sorties : out/city.glb, out/city.blend, out/preview.png, out/textures/*.png
Repère  : X = est, Y = nord, Z = haut (l'export glTF passe en Y-up), 1 unité = 1 m.
"""
import bpy, json, math, os, random, time

ROOT = os.path.dirname(os.path.abspath(__file__))
DATA = os.path.join(ROOT, "data", "osm.json")
OUT = os.path.join(ROOT, "out")
TEX = os.path.join(OUT, "textures")
os.makedirs(TEX, exist_ok=True)

LAT0, LON0 = -4.7975, 11.8503          # centre de la zone (centre-ville)
KX = 111320.0 * math.cos(math.radians(LAT0))
KY = 110574.0
FLOOR_H = 3.2                           # hauteur d'un étage (m)
TILE_W = 3.5                            # largeur d'une travée de façade (m)
SEED = 42

t0 = time.time()
bpy.ops.wm.read_factory_settings(use_empty=True)


def proj(lat, lon):
    return ((lon - LON0) * KX, (lat - LAT0) * KY)


def clean_ring(pts):
    out = []
    for p in pts:
        if not out or math.dist(p, out[-1]) > 0.05:
            out.append(p)
    if len(out) > 1 and math.dist(out[0], out[-1]) < 0.05:
        out.pop()
    return out


def signed_area(r):
    return 0.5 * sum(r[i][0] * r[(i + 1) % len(r)][1] - r[(i + 1) % len(r)][0] * r[i][1]
                     for i in range(len(r)))


def ccw(r):
    return r if signed_area(r) > 0 else list(reversed(r))


def stitch(segments):
    """Assemble des morceaux de ways (relations multipolygones) en anneaux fermés."""
    segs = [s[:] for s in segments if len(s) > 1]
    rings = []
    while segs:
        cur = segs.pop(0)
        changed = True
        while changed and math.dist(cur[0], cur[-1]) > 0.05:
            changed = False
            for i, s in enumerate(segs):
                if math.dist(cur[-1], s[0]) < 0.05:
                    cur += s[1:]
                elif math.dist(cur[-1], s[-1]) < 0.05:
                    cur += list(reversed(s))[1:]
                elif math.dist(cur[0], s[-1]) < 0.05:
                    cur = s[:-1] + cur
                elif math.dist(cur[0], s[0]) < 0.05:
                    cur = list(reversed(s))[:-1] + cur
                else:
                    continue
                segs.pop(i)
                changed = True
                break
        r = clean_ring(cur)
        if len(r) >= 3:
            rings.append(r)
    return rings


def polygons_of(el):
    if el["type"] == "way":
        r = clean_ring([proj(g["lat"], g["lon"]) for g in el.get("geometry", [])])
        return [r] if len(r) >= 3 else []
    if el["type"] == "relation":
        outers = [[proj(g["lat"], g["lon"]) for g in m.get("geometry", [])]
                  for m in el.get("members", []) if m.get("role") == "outer" and m.get("geometry")]
        return stitch(outers)
    return []


def point_in_poly(x, y, r):
    inside = False
    j = len(r) - 1
    for i in range(len(r)):
        xi, yi = r[i]
        xj, yj = r[j]
        if (yi > y) != (yj > y) and x < (xj - xi) * (y - yi) / (yj - yi) + xi:
            inside = not inside
        j = i
    return inside


# ---------------------------------------------------------------- textures
def save_image(name, w, h, pixels, non_color=False):
    img = bpy.data.images.new(name, w, h, alpha=False)
    if non_color:
        img.colorspace_settings.name = "Non-Color"
    img.pixels = pixels
    img.filepath_raw = os.path.join(TEX, name + ".png")
    img.file_format = "PNG"
    img.save()
    return img


def facade_images(name, wall, rng, size=256):
    """Une travée : mur + fenêtre encadrée + bandeau de dalle. Couleur + rugosité (G)."""
    glass = (0.10, 0.13, 0.17)
    frame = (0.80, 0.80, 0.78)
    col, rough = [], []
    for y in range(size):
        v = (y + 0.5) / size * FLOOR_H
        for x in range(size):
            u = (x + 0.5) / size * TILE_W
            win = 1.05 < u < 2.45 and 0.95 < v < 2.35
            frm = 0.93 < u < 2.57 and 0.83 < v < 2.47 and not win
            slab = v < 0.14
            n = rng.uniform(-0.025, 0.025)
            if win:
                g = 0.04 + 0.10 * (v - 0.95) / 1.4      # léger dégradé de reflet
                c = (glass[0] + g, glass[1] + g, glass[2] + g); r = 0.08
            elif frm:
                c = frame; r = 0.45
            else:
                k = 0.82 if slab else 1.0
                c = (wall[0] * k + n, wall[1] * k + n, wall[2] * k + n); r = 0.88
            col += [min(max(c[0], 0), 1), min(max(c[1], 0), 1), min(max(c[2], 0), 1), 1.0]
            rough += [0.0, r, 0.0, 1.0]                  # G = roughness, B = metallic
    return (save_image(name + "_color", size, size, col),
            save_image(name + "_mr", size, size, rough, non_color=True))


# ---------------------------------------------------------------- matériaux
def material(name, color=(0.8, 0.8, 0.8), rough=0.8, metal=0.0, img=None, mr=None):
    m = bpy.data.materials.new(name)
    try:
        m.use_nodes = True
    except Exception:
        pass
    nt = m.node_tree
    bsdf = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
    bsdf.inputs["Base Color"].default_value = (*color, 1.0)
    bsdf.inputs["Roughness"].default_value = rough
    bsdf.inputs["Metallic"].default_value = metal
    if img:
        t = nt.nodes.new("ShaderNodeTexImage"); t.image = img
        nt.links.new(t.outputs["Color"], bsdf.inputs["Base Color"])
    if mr:
        t = nt.nodes.new("ShaderNodeTexImage"); t.image = mr
        sep = nt.nodes.new("ShaderNodeSeparateColor")
        nt.links.new(t.outputs["Color"], sep.inputs["Color"])
        nt.links.new(sep.outputs["Green"], bsdf.inputs["Roughness"])
        nt.links.new(sep.outputs["Blue"], bsdf.inputs["Metallic"])
    return m


rng = random.Random(SEED)
WALLS = {  # palette typique : blanc, crème, ocre, jaune pâle, gris-bleu, saumon
    "wall_white": (0.90, 0.89, 0.85), "wall_cream": (0.91, 0.84, 0.68),
    "wall_ochre": (0.82, 0.64, 0.42), "wall_yellow": (0.93, 0.85, 0.56),
    "wall_grey": (0.74, 0.78, 0.80), "wall_salmon": (0.88, 0.68, 0.58),
}
wall_mats = []
for name, c in WALLS.items():
    img, mr = facade_images(name, c, rng)
    wall_mats.append(material(name, img=img, mr=mr))
roof_mats = [
    material("roof_concrete", (0.58, 0.57, 0.54), 0.92),
    material("roof_rust_tin", (0.45, 0.27, 0.18), 0.55, 0.35),
    material("roof_blue_tin", (0.42, 0.47, 0.52), 0.45, 0.5),
]
M_ASPHALT = material("asphalt", (0.09, 0.09, 0.10), 0.9)
M_SIDEWALK = material("sidewalk", (0.55, 0.53, 0.50), 0.85)
M_GROUND = material("ground_sand", (0.62, 0.52, 0.38), 0.95)
M_GRASS = material("grass", (0.16, 0.30, 0.09), 0.9)
M_POOL = material("pool_water", (0.05, 0.35, 0.50), 0.05)
M_TRUNK = material("tree_trunk", (0.25, 0.17, 0.11), 0.9)
M_LEAVES = [material("tree_leaves_a", (0.09, 0.24, 0.06), 0.8),
            material("tree_leaves_b", (0.14, 0.30, 0.07), 0.8)]


def make_object(name, verts, faces, mat_list, mat_idx, uvs=None, face_up=False):
    me = bpy.data.meshes.new(name)
    me.from_pydata(verts, [], faces)
    for m in mat_list:
        me.materials.append(m)
    for p in me.polygons:
        p.material_index = mat_idx[p.index]
    if uvs:
        layer = me.uv_layers.new(name="UVMap")
        for p in me.polygons:
            for k, li in enumerate(range(p.loop_start, p.loop_start + p.loop_total)):
                layer.data[li].uv = uvs[p.index][k]
    me.validate()
    me.update()
    if face_up:
        import bmesh
        bm = bmesh.new()
        bm.from_mesh(me)
        for f in bm.faces:
            if f.normal.z < 0:
                f.normal_flip()
        bm.to_mesh(me)
        bm.free()
        me.update()
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    return ob


# ---------------------------------------------------------------- données OSM
with open(DATA, encoding="utf-8") as f:
    elements = json.load(f)["elements"]


def building_height(tags, area, r):
    try:
        lv = float(tags.get("building:levels"))
    except (TypeError, ValueError):
        lv = None
    if lv is None:
        t = tags.get("building", "yes")
        if t in ("house", "residential", "hut", "shed", "garage", "roof", "kiosk"):
            lv = r.choice([1, 1, 1, 2])
        elif t in ("apartments", "hotel", "office"):
            lv = r.choice([3, 4, 5, 6])
        elif t in ("commercial", "retail"):
            lv = r.choice([1, 2, 2, 3])
        elif area < 80:
            lv = 1
        elif area < 200:
            lv = r.choice([1, 1, 2])
        elif area < 600:
            lv = r.choice([1, 2, 2, 3])
        else:
            lv = r.choice([2, 3, 4])
    return max(1.0, lv) * FLOOR_H + r.uniform(0.3, 0.8)   # + acrotère


# ---- bâtiments
BV, BF, BUV, BMI = [], [], [], []
footprints = []
nb_buildings = 0
for el in elements:
    tags = el.get("tags", {})
    if "building" not in tags:
        continue
    r = random.Random(el["id"])
    for poly in polygons_of(el):
        poly = ccw(poly)
        area = signed_area(poly)
        if area < 4:
            continue
        h = building_height(tags, area, r)
        wm = r.randrange(len(wall_mats))
        rm = len(wall_mats) + r.choice([0, 0, 1, 1, 2])
        n = len(poly)
        base = len(BV)
        BV += [(x, y, -0.3) for x, y in poly] + [(x, y, h) for x, y in poly]
        for i in range(n):
            j = (i + 1) % n
            L = math.dist(poly[i], poly[j])
            u1 = max(1, round(L / TILE_W)) if L > 1.5 else L / TILE_W
            BF.append((base + i, base + j, base + n + j, base + n + i))
            BUV.append([(0, 0), (u1, 0), (u1, h / FLOOR_H), (0, h / FLOOR_H)])
            BMI.append(wm)
        BF.append(tuple(base + n + i for i in range(n)))
        BUV.append([(x / 8.0, y / 8.0) for x, y in poly])
        BMI.append(rm)
        footprints.append(poly)
        nb_buildings += 1
make_object("Buildings", BV, BF, wall_mats + roof_mats, BMI, BUV)

# index spatial des emprises (pour ne pas planter d'arbres dans les bâtiments)
CELL = 20.0
grid = {}
for idx, poly in enumerate(footprints):
    xs = [p[0] for p in poly]; ys = [p[1] for p in poly]
    for cx in range(int(min(xs) // CELL), int(max(xs) // CELL) + 1):
        for cy in range(int(min(ys) // CELL), int(max(ys) // CELL) + 1):
            grid.setdefault((cx, cy), []).append(idx)


def in_building(x, y, margin=2.5):
    for dx in (-margin, 0, margin):
        for dy in (-margin, 0, margin):
            px, py = x + dx, y + dy
            for idx in grid.get((int(px // CELL), int(py // CELL)), ()):
                if point_in_poly(px, py, footprints[idx]):
                    return True
    return False


# ---- routes et trottoirs
WIDTH = {"motorway": 16, "trunk": 14, "primary": 14, "primary_link": 8, "secondary": 12,
         "secondary_link": 7, "tertiary": 10, "tertiary_link": 6, "residential": 7,
         "unclassified": 7, "living_street": 6, "service": 4.5, "pedestrian": 5,
         "track": 3, "footway": 2, "path": 1.5, "steps": 2, "cycleway": 2}
SIDEWALK = {"motorway", "trunk", "primary", "secondary", "tertiary", "residential", "unclassified"}


def add_strip(V, F, pts, w, z, joints=True):
    hw = w / 2
    for (x1, y1), (x2, y2) in zip(pts, pts[1:]):
        L = math.hypot(x2 - x1, y2 - y1)
        if L < 0.01:
            continue
        nx, ny = -(y2 - y1) / L * hw, (x2 - x1) / L * hw
        b = len(V)
        V += [(x1 - nx, y1 - ny, z), (x2 - nx, y2 - ny, z), (x2 + nx, y2 + ny, z), (x1 + nx, y1 + ny, z)]
        F.append((b, b + 1, b + 2, b + 3))
    if joints:
        zj = z - 0.0002          # jamais coplanaire avec les segments
        for x, y in pts:
            b = len(V)
            V += [(x + hw * math.cos(a), y + hw * math.sin(a), zj)
                  for a in (2 * math.pi * k / 12 for k in range(12))]
            F.append(tuple(range(b, b + 12)))


S = 440   # demi-côté du terrain (m) : tout est découpé à ce carré


def clip_polyline(pts, lim=S):
    """Découpe une polyligne au carré [-lim, lim]² (Liang-Barsky par segment)."""
    parts, cur = [], []
    for (x1, y1), (x2, y2) in zip(pts, pts[1:]):
        t0_, t1_ = 0.0, 1.0
        dx, dy = x2 - x1, y2 - y1
        ok = True
        for p, q in ((-dx, x1 + lim), (dx, lim - x1), (-dy, y1 + lim), (dy, lim - y1)):
            if p == 0:
                if q < 0:
                    ok = False; break
            else:
                t = q / p
                if p < 0:
                    t0_ = max(t0_, t)
                else:
                    t1_ = min(t1_, t)
        if not ok or t0_ > t1_:
            if cur:
                parts.append(cur); cur = []
            continue
        a = (x1 + dx * t0_, y1 + dy * t0_)
        b = (x1 + dx * t1_, y1 + dy * t1_)
        if not cur or math.dist(cur[-1], a) > 0.01:
            if cur:
                parts.append(cur)
            cur = [a]
        cur.append(b)
    if cur:
        parts.append(cur)
    return [p for p in parts if len(p) > 1]


RV, RF, SV, SF = [], [], [], []
road_lines = []
for el in elements:
    hw = el.get("tags", {}).get("highway")
    if el["type"] != "way" or hw not in WIDTH or "geometry" not in el:
        continue
    w = WIDTH[hw]
    # Étagement : sol 0 < herbe 0.03 < trottoir ~0.06 < route ~0.12 (+ epsilon par voie :
    # deux routes qui se croisent ne sont jamais exactement coplanaires).
    eps = (el["id"] % 9) * 0.0005
    for pts in clip_polyline([proj(g["lat"], g["lon"]) for g in el["geometry"]]):
        add_strip(RV, RF, pts, w, 0.12 + (0.006 if w >= 10 else 0.0) + eps)
        if hw in SIDEWALK:
            add_strip(SV, SF, pts, w + 4.0, 0.06 + eps)
            road_lines.append((pts, w))
make_object("Roads", RV, RF, [M_ASPHALT], [0] * len(RF), face_up=True)
make_object("Sidewalks", SV, SF, [M_SIDEWALK], [0] * len(SF), face_up=True)

# ---- espaces verts et piscines
GV, GF, PV, PF = [], [], [], []
for el in elements:
    t = el.get("tags", {})
    if "building" in t:
        continue
    is_grass = t.get("landuse") in ("grass", "meadow", "recreation_ground", "village_green") \
        or t.get("leisure") in ("park", "garden", "pitch") or t.get("natural") in ("grassland", "scrub", "wood")
    is_pool = t.get("leisure") == "swimming_pool"
    if not (is_grass or is_pool):
        continue
    for poly in polygons_of(el):
        poly = ccw(poly)
        V, F, z = (PV, PF, 0.09) if is_pool else (GV, GF, 0.03 + (el["id"] % 7) * 0.0005)
        b = len(V)
        V += [(x, y, z) for x, y in poly]
        F.append(tuple(range(b, b + len(poly))))
if GF:
    make_object("Grass", GV, GF, [M_GRASS], [0] * len(GF), face_up=True)
if PF:
    make_object("Pools", PV, PF, [M_POOL], [0] * len(PF), face_up=True)

# ---- sol
make_object("Ground", [(-S, -S, 0), (S, -S, 0), (S, S, 0), (-S, S, 0)], [(0, 1, 2, 3)], [M_GROUND], [0],
            face_up=True)

# ---- arbres le long des rues (low-poly : tronc hexagonal + couronne)
TV, TF, TMI = [], [], []


def add_tree(x, y, r):
    h = r.uniform(4.0, 7.5)
    tr = 0.18
    b = len(TV)
    for k in range(6):
        a = 2 * math.pi * k / 6
        TV.append((x + tr * math.cos(a), y + tr * math.sin(a), 0))
    for k in range(6):
        a = 2 * math.pi * k / 6
        TV.append((x + tr * math.cos(a), y + tr * math.sin(a), h * 0.6))
    for k in range(6):
        TF.append((b + k, b + (k + 1) % 6, b + 6 + (k + 1) % 6, b + 6 + k)); TMI.append(0)
    # couronne : octaèdre étiré, 8 faces
    cr = r.uniform(1.8, 3.2)
    cz = h * 0.6 + cr * 0.7
    b = len(TV)
    ring_pts = [(x + cr * math.cos(2 * math.pi * k / 6 + 0.3), y + cr * math.sin(2 * math.pi * k / 6 + 0.3), cz)
                for k in range(6)]
    TV.extend(ring_pts + [(x, y, cz + cr * 0.9), (x, y, cz - cr * 0.6)])
    leaf = 1 + r.randrange(len(M_LEAVES))
    for k in range(6):
        TF.append((b + k, b + (k + 1) % 6, b + 6)); TMI.append(leaf)
        TF.append((b + (k + 1) % 6, b + k, b + 7)); TMI.append(leaf)


nb_trees = 0
tr_rng = random.Random(SEED + 1)
for pts, w in road_lines:
    for (x1, y1), (x2, y2) in zip(pts, pts[1:]):
        L = math.hypot(x2 - x1, y2 - y1)
        if L < 1:
            continue
        ux, uy = (x2 - x1) / L, (y2 - y1) / L
        d = tr_rng.uniform(4, 12)
        while d < L:
            for side in (-1, 1):
                if tr_rng.random() < 0.35:
                    off = w / 2 + 2.6
                    x = x1 + ux * d - uy * off * side
                    y = y1 + uy * d + ux * off * side
                    if abs(x) < S - 5 and abs(y) < S - 5 and not in_building(x, y):
                        add_tree(x, y, tr_rng); nb_trees += 1
            d += tr_rng.uniform(10, 18)
if TF:
    make_object("Trees", TV, TF, [M_TRUNK] + M_LEAVES, TMI)

print(f"[city] bâtiments={nb_buildings} routes={len(RF)} quads arbres={nb_trees} "
      f"({time.time() - t0:.1f}s)")

# ---------------------------------------------------------------- export glTF
glb = os.path.join(OUT, "city.glb")
bpy.ops.export_scene.gltf(filepath=glb, export_format="GLB", export_yup=True, export_apply=True)
print(f"[city] export {glb} ({os.path.getsize(glb) / 1e6:.1f} Mo)")

# ---------------------------------------------------------------- aperçu
scene = bpy.context.scene
world = bpy.data.worlds.new("Sky")
scene.world = world
try:
    world.use_nodes = True
except Exception:
    pass
bg = next(n for n in world.node_tree.nodes if n.type == "BACKGROUND")
bg.inputs["Color"].default_value = (0.55, 0.70, 0.95, 1)
bg.inputs["Strength"].default_value = 0.9

sun = bpy.data.objects.new("Sun", bpy.data.lights.new("Sun", "SUN"))
sun.data.energy = 4.5
sun.data.angle = math.radians(1.5)
sun.rotation_euler = (math.radians(50), 0, math.radians(35))
scene.collection.objects.link(sun)

cam = bpy.data.objects.new("Camera", bpy.data.cameras.new("Camera"))
cam.data.lens = 32
cam.data.clip_end = 3000
cam.location = (-330, -380, 230)
scene.collection.objects.link(cam)
direction = -cam.location.normalized() if hasattr(cam.location, "normalized") else None
import mathutils
look = (mathutils.Vector((0, 0, 0)) - cam.location).to_track_quat("-Z", "Y")
cam.rotation_euler = look.to_euler()
scene.camera = cam

scene.render.resolution_x, scene.render.resolution_y = 1600, 900
scene.render.filepath = os.path.join(OUT, "preview.png")
# Cycles sur CPU : EEVEE plante avec certains pilotes OpenGL (ARB_shader_draw_parameters absent).
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(OUT, "city.blend"))
scene.render.engine = "CYCLES"
scene.cycles.device = "CPU"
scene.cycles.samples = 24
scene.cycles.use_denoising = True
try:
    scene.view_settings.view_transform = "AgX"
except TypeError:
    pass
try:
    bpy.ops.render.render(write_still=True)
    print("[city] aperçu", scene.render.filepath)
except Exception as e:
    print("[city] rendu EEVEE impossible :", e)

bpy.ops.wm.save_as_mainfile(filepath=os.path.join(OUT, "city.blend"))
print(f"[city] terminé en {time.time() - t0:.1f}s")
