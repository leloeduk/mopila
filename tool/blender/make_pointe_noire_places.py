"""Crée les 9 lieux du pack Pointe-Noire en Blender avec Python.

Les photographies externes ne sont pas téléchargées : les licences doivent être
vérifiées sur Commons. Le script crée des interprétations 3D procédurales et
conserve les liens, licences et notes dans les propriétés personnalisées.

Usage depuis la racine du projet :
  blender --background --factory-startup --python tool/blender/make_pointe_noire_places.py

Options :
  --json chemin.json     fichier JSON à utiliser
  --preview chemin.png   rend une image de la scène complète
  --only PN001           crée/exporte uniquement ce lieu
"""
import bpy
import json
import math
import os
import sys
from mathutils import Vector

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(SCRIPT_DIR, "..", ".."))
DEFAULT_JSON = os.path.join(SCRIPT_DIR, "data", "pointe_noire_places.json")
BUILD_DIR = os.path.join(ROOT, "build", "blender_places")
MODELS_DIR = os.path.join(ROOT, "assets", "models")
os.makedirs(BUILD_DIR, exist_ok=True)
os.makedirs(MODELS_DIR, exist_ok=True)

argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []


def arg_value(name, default=None):
    if name not in argv:
        return default
    i = argv.index(name)
    return argv[i + 1] if i + 1 < len(argv) else default


JSON_PATH = arg_value("--json", DEFAULT_JSON)
PREVIEW_PATH = arg_value("--preview")
ONLY = arg_value("--only")

bpy.ops.wm.read_factory_settings(use_empty=True)


def material(name, color, rough=0.75, metal=0.0):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    bsdf = next(node for node in mat.node_tree.nodes if node.type == "BSDF_PRINCIPLED")
    bsdf.inputs["Base Color"].default_value = (*color, 1.0)
    bsdf.inputs["Roughness"].default_value = rough
    bsdf.inputs["Metallic"].default_value = metal
    return mat


MATS = {
    "ground": material("terrain_sable", (0.55, 0.48, 0.35)),
    "road": material("route", (0.10, 0.11, 0.12), 0.92),
    "sidewalk": material("trottoir", (0.62, 0.60, 0.56)),
    "white": material("blanc", (0.88, 0.87, 0.82)),
    "cream": material("creme", (0.83, 0.72, 0.55)),
    "blue": material("bleu", (0.12, 0.28, 0.48)),
    "green": material("vert", (0.12, 0.38, 0.21)),
    "red": material("rouge", (0.62, 0.12, 0.10)),
    "yellow": material("jaune", (0.92, 0.68, 0.12)),
    "glass": material("verre", (0.25, 0.48, 0.55), 0.12, 0.25),
    "dark": material("fonce", (0.12, 0.13, 0.14), 0.65),
    "bronze": material("bronze", (0.35, 0.20, 0.10), 0.35, 0.75),
    "sign": material("panneau", (0.07, 0.10, 0.13)),
}


def move_to_collection(obj, collection):
    for c in list(obj.users_collection):
        c.objects.unlink(obj)
    collection.objects.link(obj)


def parent(obj, root):
    obj.parent = root


def add_cube(name, root, collection, loc, dims, mat, rot=(0, 0, 0)):
    bpy.ops.mesh.primitive_cube_add(size=1, location=(0, 0, 0))
    obj = bpy.context.object
    obj.name = name
    obj.dimensions = dims
    obj.rotation_euler = rot
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    obj.location = loc
    obj.data.materials.append(mat)
    move_to_collection(obj, collection)
    parent(obj, root)
    return obj


def add_cylinder(name, root, collection, loc, radius, depth, mat, vertices=24, rot=(0, 0, 0)):
    bpy.ops.mesh.primitive_cylinder_add(vertices=vertices, radius=radius, depth=depth, location=(0, 0, 0))
    obj = bpy.context.object
    obj.name = name
    obj.rotation_euler = rot
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    obj.location = loc
    obj.data.materials.append(mat)
    move_to_collection(obj, collection)
    parent(obj, root)
    return obj


def add_cone(name, root, collection, loc, radius1, radius2, depth, mat, vertices=24, rot=(0, 0, 0)):
    bpy.ops.mesh.primitive_cone_add(vertices=vertices, radius1=radius1, radius2=radius2,
                                    depth=depth, location=(0, 0, 0))
    obj = bpy.context.object
    obj.name = name
    obj.rotation_euler = rot
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    obj.location = loc
    obj.data.materials.append(mat)
    move_to_collection(obj, collection)
    parent(obj, root)
    return obj


def make_ground(root, collection):
    add_cube("sol", root, collection, (0, 0, -0.12), (14, 14, 0.24), MATS["ground"])


def make_station(root, collection, old=False):
    base = MATS["cream"] if old else MATS["white"]
    add_cube("gare_corps", root, collection, (0, 0, 1.8), (8.8, 4.8, 3.6), base)
    add_cube("gare_toit", root, collection, (0, 0, 4.0), (9.8, 5.8, 0.35), MATS["red"] if old else MATS["blue"])
    add_cube("gare_auvent", root, collection, (0, -3.0, 2.7), (9.8, 1.6, 0.25), MATS["dark"])
    add_cube("gare_plateforme", root, collection, (0, -4.0, 0.15), (11.5, 2.0, 0.3), MATS["sidewalk"])
    for x in (-3.6, -1.8, 0, 1.8, 3.6):
        add_cylinder("colonne", root, collection, (x, -3.0, 1.45), 0.12, 2.8, MATS["white"], 12)
    for x in (-2.8, 0, 2.8):
        add_cube("fenetre", root, collection, (x, -2.43, 2.0), (1.2, 0.12, 1.35), MATS["glass"])
    if old:
        add_cube("aile_gauche", root, collection, (-5.2, 0.3, 1.25), (2.0, 3.2, 2.5), MATS["cream"])
        add_cube("aile_droite", root, collection, (5.2, 0.3, 1.25), (2.0, 3.2, 2.5), MATS["cream"])


def make_street(root, collection, variant=0):
    add_cube("route", root, collection, (0, 0, 0.05), (14, 5.5, 0.1), MATS["road"])
    add_cube("trottoir_gauche", root, collection, (0, -3.7, 0.12), (14, 1.4, 0.24), MATS["sidewalk"])
    add_cube("trottoir_droit", root, collection, (0, 3.7, 0.12), (14, 1.4, 0.24), MATS["sidewalk"])
    heights = (2.8, 4.2, 3.4, 5.2) if variant else (3.5, 2.6, 4.4, 3.2)
    colors = (MATS["cream"], MATS["blue"], MATS["white"], MATS["yellow"])
    for i, (x, y, h) in enumerate(((-5.2, -4.8, heights[0]), (-1.8, -4.8, heights[1]),
                                    (2.2, -4.8, heights[2]), (5.5, -4.8, heights[3]))):
        add_cube("immeuble", root, collection, (x, y, h / 2), (2.5, 2.2, h), colors[i])
    for i, (x, y, h) in enumerate(((-4.5, 4.8, heights[2]), (-0.5, 4.8, heights[3]),
                                    (3.7, 4.8, heights[1]), (6.0, 4.8, heights[0]))):
        add_cube("immeuble", root, collection, (x, y, h / 2), (2.2, 2.2, h), colors[(i + 1) % 4])
    for x in (-5.5, 0, 5.5):
        add_cylinder("lampadaire", root, collection, (x, -2.6, 1.8), 0.08, 3.6, MATS["dark"], 12)
        add_cube("luminaire", root, collection, (x, -2.6, 3.7), (0.5, 0.25, 0.18), MATS["yellow"])


def make_hut(root, collection):
    add_cylinder("case_murs", root, collection, (0, 0, 1.25), 3.6, 2.5, MATS["cream"], 24)
    add_cone("case_toit", root, collection, (0, 0, 3.75), 4.7, 0.15, 2.5, MATS["red"], 24)
    add_cube("case_porte", root, collection, (0, -3.56, 1.05), (1.1, 0.15, 1.8), MATS["dark"])
    add_cube("case_fenetre", root, collection, (2.15, -2.86, 1.55), (1.0, 0.15, 0.8), MATS["glass"],
             rot=(0, 0, math.radians(34)))


def make_boulevard(root, collection):
    add_cube("boulevard", root, collection, (0, 0, 0.06), (14, 7.0, 0.12), MATS["road"])
    add_cube("terre_plein", root, collection, (0, 0, 0.16), (14, 0.8, 0.2), MATS["green"])
    for x in (-5.5, -2.0, 2.0, 5.5):
        add_cube("immeuble", root, collection, (x, -4.8, 2.5), (2.8, 2.2, 5.0), MATS["white"])
        add_cube("immeuble", root, collection, (x, 4.8, 2.1), (2.8, 2.2, 4.2), MATS["blue"])
    for x in (-5.5, 0, 5.5):
        add_cylinder("palme_tronc", root, collection, (x, 0, 1.2), 0.16, 2.4, MATS["bronze"], 12)
        add_cone("palme", root, collection, (x, 0, 2.8), 1.6, 0.0, 1.2, MATS["green"], 12)


def make_collage(root, collection):
    for i, (x, y, color) in enumerate(((-3.2, 2.1, MATS["blue"]), (3.2, 2.1, MATS["cream"]),
                                       (-3.2, -2.1, MATS["green"]), (3.2, -2.1, MATS["red"]))):
        add_cube("vue", root, collection, (x, y, 2.3), (5.8, 0.22, 3.6), color)
        add_cube("cadre", root, collection, (x, y, 2.31), (6.2, 0.15, 4.0), MATS["dark"])
    add_cube("socle_collage", root, collection, (0, 0, 0.2), (13.5, 9.0, 0.4), MATS["sign"])


def make_memorial(root, collection):
    add_cylinder("socle", root, collection, (0, 0, 0.5), 3.5, 1.0, MATS["cream"], 32)
    add_cylinder("socle_sup", root, collection, (0, 0, 1.2), 2.7, 0.5, MATS["white"], 32)
    add_cube("memorial", root, collection, (0, 0, 3.0), (1.4, 1.4, 3.2), MATS["bronze"])
    add_cone("pointe", root, collection, (0, 0, 5.2), 1.1, 0.0, 1.2, MATS["bronze"], 4)
    add_cube("plaque", root, collection, (0, -1.45, 2.4), (2.2, 0.12, 1.1), MATS["dark"])


def make_roundabout(root, collection):
    add_cylinder("rond_point", root, collection, (0, 0, 0.12), 6.3, 0.24, MATS["road"], 48)
    add_cylinder("ilot", root, collection, (0, 0, 0.35), 2.5, 0.35, MATS["green"], 32)
    add_cylinder("monument", root, collection, (0, 0, 1.7), 0.55, 2.7, MATS["bronze"], 16)
    add_cone("monument_pointe", root, collection, (0, 0, 3.4), 0.8, 0.0, 1.2, MATS["bronze"], 16)
    for rot in (0, math.pi / 2):
        add_cube("voie", root, collection, (0, 0, 0.08), (15, 2.2, 0.16), MATS["road"], rot=(0, 0, rot))


def make_label(root, collection, place):
    add_cube("panneau", root, collection, (0, -5.8, 2.0), (10.5, 0.25, 3.2), MATS["sign"])
    bpy.ops.object.text_add(location=(0, 0, 0))
    text = bpy.context.object
    text.name = "etiquette"
    text.data.body = f"{place['id']}\n{place['name']}"
    text.data.align_x = "CENTER"
    text.data.align_y = "CENTER"
    text.data.size = 0.48
    text.data.extrude = 0.025
    text.data.fill_mode = "BOTH"
    text.data.materials.append(MATS["white"])
    text.location = (0, -5.95, 2.0)
    text.rotation_euler = (math.radians(90), 0, 0)
    text.scale = (0.8, 0.8, 0.8)
    move_to_collection(text, collection)
    parent(text, root)
    return text


def set_metadata(root, place):
    for key in ("id", "name", "category", "area", "difficulty", "image_page",
                "download_page", "license", "note"):
        root[key] = place.get(key, "")


def create_place(place, index):
    col = index % 3
    row = index // 3
    collection = bpy.data.collections.new(f"place_{place['id']}")
    bpy.context.scene.collection.children.link(collection)
    root = bpy.data.objects.new(f"root_{place['id']}", None)
    root.location = ((col - 1) * 18, (1 - row) * 18, 0)
    collection.objects.link(root)
    set_metadata(root, place)
    make_ground(root, collection)

    category = place["category"]
    if category == "historique":
        make_station(root, collection, old=place["id"] == "PN002")
    elif category == "rue / paysage urbain":
        make_street(root, collection, variant=place["id"] == "PN004")
    elif category == "architecture / place":
        make_hut(root, collection)
    elif category == "paysage urbain":
        make_boulevard(root, collection)
    elif category == "panorama / collage":
        make_collage(root, collection)
    elif category == "monument / mémorial":
        make_memorial(root, collection)
    elif category == "espace public":
        make_roundabout(root, collection)
    else:
        make_station(root, collection)

    label = make_label(root, collection, place)
    geometry = [obj for obj in collection.objects if obj != root and obj != label]
    return root, geometry, label


def export_place(place, root, geometry):
    bpy.ops.object.select_all(action="DESELECT")
    selected = [root] + geometry
    for obj in selected:
        obj.select_set(True)
    bpy.context.view_layer.objects.active = root
    filename = f"{place['id'].lower()}_{place['name'].lower()}"
    filename = "".join(c if c.isalnum() else "_" for c in filename)
    filename = "_".join(part for part in filename.split("_") if part)
    path = os.path.join(MODELS_DIR, filename + ".glb")
    try:
        bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True,
                                  export_yup=True, export_apply=True, export_extras=True)
    except TypeError:
        bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True,
                                  export_yup=True, export_apply=True)
    print(f"[export] {path}")


def setup_scene():
    scene = bpy.context.scene
    scene.world = bpy.data.worlds.new("ciel")
    scene.world.use_nodes = True
    background = next(node for node in scene.world.node_tree.nodes if node.type == "BACKGROUND")
    background.inputs["Color"].default_value = (0.55, 0.68, 0.82, 1)
    background.inputs["Strength"].default_value = 0.8

    bpy.ops.object.light_add(type="SUN", location=(0, 0, 20))
    sun = bpy.context.object
    sun.name = "soleil"
    sun.rotation_euler = (math.radians(35), 0, math.radians(-35))
    sun.data.energy = 3.0

    bpy.ops.object.camera_add(location=(0, -68, 66))
    camera = bpy.context.object
    camera.name = "camera_scene"
    camera.data.lens = 38
    target = (0, 0, 6)
    camera.rotation_euler = (Vector(target) - camera.location).to_track_quat("-Z", "Y").to_euler()
    scene.camera = camera


def render_preview(path):
    scene = bpy.context.scene
    try:
        scene.render.engine = "BLENDER_EEVEE_NEXT"
    except TypeError:
        scene.render.engine = "BLENDER_EEVEE"
    scene.render.resolution_x = 1600
    scene.render.resolution_y = 900
    scene.render.resolution_percentage = 100
    scene.render.image_settings.file_format = "PNG"
    scene.render.filepath = path
    bpy.ops.render.render(write_still=True)
    print(f"[preview] {path}")


with open(JSON_PATH, encoding="utf-8") as f:
    places = json.load(f)

if ONLY:
    places = [p for p in places if p["id"] == ONLY]
    if not places:
        raise ValueError(f"Lieu inconnu: {ONLY}")

setup_scene()
created = []
for index, place in enumerate(places):
    root, geometry, label = create_place(place, index)
    created.append((place, root, geometry, label))
    export_place(place, root, geometry)

blend_path = os.path.join(BUILD_DIR, "pointe_noire_places.blend")
bpy.ops.wm.save_as_mainfile(filepath=blend_path)
print(f"[blend] {blend_path}")

if PREVIEW_PATH:
    render_preview(PREVIEW_PATH)
