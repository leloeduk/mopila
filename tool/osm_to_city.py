"""Converts an Overpass JSON export into the compact city file the game loads.

Usage:
    python tool/osm_to_city.py SRC.osm.json DST.json [south,west,north,east] [name] [tile_m]

With tile_m (e.g. 400), a whole city is split for streaming: DST.json keeps the
road graph, controls, areas, sea, rails and places; buildings and trees go to
one small file per tile in a folder named after DST (DST_stem/<ix>_<iz>.json),
loaded around the car while driving.

(tool/fetch_city.py downloads the Overpass export and calls this for every
city of the game.)

Coordinates are local metres: x points east, z points north, origin at the
centre of the bounding box. Distances are stored as integer decimetres.

Map data (c) OpenStreetMap contributors, ODbL 1.0.
"""

import json
import math
import random
import sys
from collections import defaultdict

import mapbox_earcut as earcut
import numpy as np
from shapely.geometry import LineString, Point, Polygon, box
from shapely.ops import linemerge, split, unary_union

BBOX = (-4.807, 11.836, -4.786, 11.863)  # south, west, north, east
NAME = "Pointe-Noire — Centre-ville"
LAT0 = LON0 = KX = 0.0
KZ = 110574.0
TILE = 0.0  # metres; 0 = everything in one file
HOME = None  # (lat, lon) where drives start; None = centre of BBOX


def configure(bbox, name, tile=0.0, home=None):
    global BBOX, NAME, LAT0, LON0, KX, TILE, HOME
    BBOX, NAME, TILE, HOME = bbox, name, tile, home
    LAT0 = (BBOX[0] + BBOX[2]) / 2
    LON0 = (BBOX[1] + BBOX[3]) / 2
    KX = 111320.0 * math.cos(math.radians(LAT0))


configure(BBOX, NAME)

DRIVABLE = {
    "trunk": 5, "trunk_link": 4, "primary": 4, "primary_link": 3,
    "secondary": 3, "secondary_link": 2, "tertiary": 2, "tertiary_link": 2,
    "unclassified": 1, "residential": 1, "living_street": 1, "road": 1,
    "service": 0,
}
WIDTH = {5: 13.0, 4: 11.0, 3: 9.5, 2: 8.0, 1: 6.5, 0: 4.5}


def proj(lat, lon):
    return ((lon - LON0) * KX, (lat - LAT0) * KZ)


def dm(v):
    return int(round(v * 10))


def simplify(pts, tol):
    if len(pts) < 3:
        return pts
    s = list(LineString(pts).simplify(tol, preserve_topology=False).coords)
    return s if len(s) >= 2 else [pts[0], pts[-1]]


def triangulate(poly):
    """Earcut triangulation of a shapely polygon (holes ignored)."""
    ext = list(poly.exterior.coords)[:-1]
    if len(ext) < 3:
        return ext, []
    arr = np.array(ext, dtype=np.float64).reshape(-1, 2)
    tri = earcut.triangulate_float64(arr, np.array([len(ext)], dtype=np.uint32))
    return ext, [int(i) for i in tri]


def ccw(pts):
    a = 0.0
    for i in range(len(pts)):
        x1, z1 = pts[i]
        x2, z2 = pts[(i + 1) % len(pts)]
        a += x1 * z2 - x2 * z1
    return pts if a > 0 else pts[::-1]


def infill(buildings, edges, areas, sea, rails, area):
    """OpenStreetMap misses many houses in African cities: whole blocks of
    Pointe-Noire have streets but no buildings. Fill the empty street fronts
    of the built-up parts with houses facing the street (1-2 storeys, taller
    and shops on the main roads), the way the real blocks are lined."""
    from shapely.strtree import STRtree
    from shapely import affinity

    def ring_poly(flat):
        return Polygon([(flat[i] / 10, flat[i + 1] / 10) for i in range(0, len(flat), 2)])

    osm = [ring_poly(b[2]) for b in buildings]
    centres = STRtree([p.centroid for p in osm]) if osm else None
    blocked = [p.buffer(1.2) for p in osm]
    for e in edges:
        if len(e["p"]) > 1:
            blocked.append(LineString(e["p"]).buffer(e["w"] / 2 + 1.8, cap_style=2))
    for a in areas:
        if a[0] in ("park", "pitch", "water", "pool", "sand", "port", "lot", "grass"):
            p = ring_poly(a[1])
            if p.is_valid:
                blocked.append(p)
    if sea:
        blocked.append(ring_poly(sea[0]).buffer(25))
    for r in rails:
        pts = [(r[i] / 10, r[i + 1] / 10) for i in range(0, len(r), 2)]
        if len(pts) > 1:
            blocked.append(LineString(pts).buffer(7))
    tree = STRtree(blocked)
    added = []
    grid = defaultdict(list)

    def free(poly):
        for i in tree.query(poly, predicate="intersects"):
            return False
        cx, cz = int(poly.centroid.x // 40), int(poly.centroid.y // 40)
        for gx in (cx - 1, cx, cx + 1):
            for gz in (cz - 1, cz, cz + 1):
                for q in grid[(gx, gz)]:
                    if q.intersects(poly):
                        return False
        return True

    rnd = random.Random(7)
    inner = area.buffer(-5)
    for e in edges:
        if e["c"] in ("motorway", "trunk", "service", "track", "footway", "path") or len(e["p"]) < 2:
            continue
        line = LineString(e["p"])
        if line.length < 16:
            continue
        main = e["rank"] >= 3
        for side in (1, -1):
            s = 4.0
            while s < line.length - 4:
                wf = rnd.uniform(8, 13) if not main else rnd.uniform(10, 18)
                depth = rnd.uniform(9, 15) if not main else rnd.uniform(12, 20)
                p = line.interpolate(s + wf / 2)
                q = line.interpolate(min(line.length, s + wf / 2 + 1))
                dx, dz = q.x - p.x, q.y - p.y
                n = math.hypot(dx, dz) or 1
                dx, dz = dx / n, dz / n
                nx, nz = -dz * side, dx * side
                off = e["w"] / 2 + 2.6 + depth / 2
                cx, cz = p.x + nx * off, p.y + nz * off
                s += wf + rnd.uniform(0.6, 3.5)
                if centres is None:
                    continue
                c = Point(cx, cz)
                near = osm[centres.nearest(c)].centroid
                if near.distance(c) > 140 or not inner.contains(c):
                    continue  # bush or outside the town
                ang = math.atan2(dz, dx)
                # Front row on the street, then a second row behind it (the
                # yards of the parcelles are built up too).
                for row in (0, 1):
                    if row == 1:
                        depth2 = rnd.uniform(8, 13)
                        off2 = off + depth / 2 + rnd.uniform(2.0, 4.0) + depth2 / 2
                        cx2, cz2 = p.x + nx * off2, p.y + nz * off2
                        w2, d2 = wf * rnd.uniform(0.7, 1.0), depth2
                    else:
                        cx2, cz2, w2, d2 = cx, cz, wf, depth
                    rect = affinity.rotate(box(-w2 / 2, -d2 / 2, w2 / 2, d2 / 2), ang, use_radians=True)
                    rect = affinity.translate(rect, cx2, cz2)
                    if not free(rect):
                        if row == 0:
                            break
                        continue
                    added.append(rect)
                    grid[(int(cx2 // 40), int(cz2 // 40))].append(rect)
                    if main and row == 0:
                        levels, style = rnd.choice([(2, 3), (3, 3), (2, 2), (4, 2), (1, 3)])
                    else:
                        levels, style = rnd.choice([(1, 1), (1, 1), (1, 1), (2, 1), (2, 2)])
                    h = levels * 3.1 + rnd.uniform(0.2, 0.9)
                    ring, tri = triangulate(Polygon(ccw(list(rect.exterior.coords)[:-1])))
                    if tri:
                        buildings.append([dm(h), style, [c2 for pt in ring for c2 in (dm(pt[0]), dm(pt[1]))], tri])
    print(f"infill: {len(added)} houses added on empty street fronts")


def sea_from_coast(coast, world):
    """The sea inside [world]: the box is cut along every coastline piece and
    each face is water when it lies on the right of the nearest coastline
    (OSM draws coastlines with the land on the left). Keeps the biggest body
    of water (bays and the open sea are one), as [ring, triangles]."""
    from shapely.ops import nearest_points, polygonize

    lines = [ln.intersection(world) for ln in coast]
    lines = [g for ln in lines for g in getattr(ln, "geoms", [ln]) if g.geom_type == "LineString" and g.length > 1]
    if not lines:
        return []
    faces = list(polygonize(unary_union([world.exterior] + lines)))
    water = []
    for f in faces:
        if f.area < 400:
            continue
        p = f.representative_point()
        ln = min(lines, key=lambda g: g.distance(p))
        q = nearest_points(ln, p)[0]
        d = ln.project(q)
        a = ln.interpolate(max(0.0, d - 1))
        b = ln.interpolate(min(ln.length, d + 1))
        dx, dz = b.x - a.x, b.y - a.y
        cross = dx * (p.y - q.y) - dz * (p.x - q.x)
        if cross < 0:  # right of the coastline: water
            water.append(f)
    if not water:
        return []
    merged = unary_union(water)
    part = max(getattr(merged, "geoms", [merged]), key=lambda g: g.area).simplify(1.0)
    ring, tri = triangulate(Polygon(ccw(list(part.exterior.coords)[:-1])))
    if not tri:
        return []
    return [[c for p in ring for c in (dm(p[0]), dm(p[1]))], tri]


def main(src, dst):
    random.seed(4)
    data = json.load(open(src, encoding="utf8"))
    els = data["elements"]
    minx, minz = proj(BBOX[0], BBOX[1])
    maxx, maxz = proj(BBOX[2], BBOX[3])
    area = box(minx, minz, maxx, maxz)
    keep = area.buffer(60)

    # ------------------------------------------------------------- roads
    ways = []
    node_pos = {}
    use = defaultdict(int)
    for e in els:
        t = e.get("tags", {})
        if e["type"] != "way" or t.get("highway") not in DRIVABLE:
            continue
        if t.get("area") == "yes" or t.get("access") in ("private", "no"):
            continue
        ids = e["nodes"]
        for nid, g in zip(ids, e["geometry"]):
            node_pos[nid] = proj(g["lat"], g["lon"])
        ways.append(e)
        for i, nid in enumerate(ids):
            use[nid] += 2 if i in (0, len(ids) - 1) else 1

    names = []
    name_idx = {}

    def name_id(n):
        if not n:
            return -1
        if n not in name_idx:
            name_idx[n] = len(names)
            names.append(n)
        return name_idx[n]

    gnodes = {}
    edges = []

    def gnode(nid):
        if nid not in gnodes:
            gnodes[nid] = len(gnodes)
        return gnodes[nid]

    for w in ways:
        t = w["tags"]
        rank = DRIVABLE[t["highway"]]
        ids = w["nodes"]
        oneway = t.get("oneway") in ("yes", "1", "true") or t.get("junction") == "roundabout"
        if t.get("oneway") == "-1":
            ids = ids[::-1]
            oneway = True
        width = WIDTH[rank]
        try:
            lanes = int(t.get("lanes", "0"))
        except ValueError:
            lanes = 0
        if lanes:
            width = max(4.0, lanes * 3.3 + (0 if oneway else 0.6))
        elif oneway and rank <= 2:
            width = max(4.5, width * 0.65)
        if t.get("junction") == "roundabout":
            width = max(width, 8.0)
        surface = t.get("surface", "")
        sand = surface in ("sand", "ground", "dirt", "unpaved", "gravel")
        try:
            vmax = int(t.get("maxspeed", "0"))
        except ValueError:
            vmax = 0
        start = 0
        for i in range(1, len(ids)):
            if i == len(ids) - 1 or use[ids[i]] > 1:
                seg = ids[start : i + 1]
                pts = [node_pos[n] for n in seg]
                ls = LineString(pts) if len(pts) > 1 else None
                if ls is not None and ls.length > 0.5 and ls.intersects(keep):
                    edges.append(
                        {
                            "a": gnode(seg[0]),
                            "b": gnode(seg[-1]),
                            "p": simplify(pts, 0.4),
                            "w": round(width, 1),
                            "rank": rank,
                            "c": t["highway"],
                            "n": name_id(t.get("name")),
                            "o": 1 if oneway else 0,
                            "r": 1 if t.get("junction") == "roundabout" else 0,
                            "s": 1 if sand else 0,
                            "v": vmax,
                        }
                    )
                start = i

    pos = [None] * len(gnodes)
    for nid, i in gnodes.items():
        pos[i] = node_pos[nid]

    # Largest connected component of the non-service graph: where AI drives.
    adj = defaultdict(list)
    for k, e in enumerate(edges):
        if e["rank"] >= 1:
            adj[e["a"]].append(k)
            adj[e["b"]].append(k)
    seen, best = set(), set()
    for start in list(adj):
        if start in seen:
            continue
        comp, stack = set(), [start]
        while stack:
            n = stack.pop()
            if n in comp:
                continue
            comp.add(n)
            for k in adj[n]:
                e = edges[k]
                stack.append(e["b"] if e["a"] == n else e["a"])
        seen |= comp
        if len(comp) > len(best):
            best = comp
    for e in edges:
        e["d"] = 1 if e["rank"] >= 1 and e["a"] in best and e["b"] in best else 0

    # ------------------------------------------------------- junction control
    inc = defaultdict(list)
    for k, e in enumerate(edges):
        inc[e["a"]].append(k)
        inc[e["b"]].append(k)

    real_lights = []
    for e in els:
        t = e.get("tags", {})
        if e["type"] == "node" and t.get("highway") == "traffic_signals":
            real_lights.append(proj(e["lat"], e["lon"]))

    def near_junction(p, maxd):
        bestn, bd = None, maxd
        for n, ks in inc.items():
            if len(ks) < 3:
                continue
            d = math.dist(pos[n], p)
            if d < bd:
                bestn, bd = n, d
        return bestn

    lights = {}
    for p in real_lights:
        n = near_junction(p, 30)
        if n is not None:
            lights[n] = "osm"

    stops, yields = [], []
    candidates = []
    for n, ks in inc.items():
        if len(ks) < 3:
            continue
        if not area.contains(Point(pos[n])):
            continue
        if any(edges[k]["r"] for k in ks):
            continue
        ranks = [edges[k]["rank"] for k in ks]
        major = [k for k in ks if edges[k]["rank"] >= 2]
        road_names = {edges[k]["n"] for k in major}
        if len(major) >= 3 and len(road_names) >= 2 and sorted(ranks)[-2] >= 3:
            candidates.append((sum(sorted(ranks)[-3:]), n))
    candidates.sort(reverse=True)
    max_lights = max(18, int(area.area / 1e6 * 2.5))  # ~18 for a 7 km2 centre
    for _, n in candidates:
        if len(lights) >= max_lights:
            break
        if all(math.dist(pos[n], pos[m]) > 140 for m in lights):
            lights[n] = "sim"

    for n, ks in inc.items():
        if len(ks) < 3 or n in lights:
            continue
        ring = [k for k in ks if edges[k]["r"]]
        if ring:
            for k in ks:
                e = edges[k]
                if e["r"]:
                    continue
                # Approach toward the roundabout: edge ends at n, or is two-way.
                if e["b"] == n or not e["o"]:
                    yields.append([k, n])
            continue
        top = max(edges[k]["rank"] for k in ks)
        if top < 2:
            continue  # equal minor streets: priority to the right
        for k in ks:
            e = edges[k]
            if e["rank"] >= top or e["rank"] < 1:
                continue
            if e["o"] and e["a"] == n:
                continue  # one-way leaving the junction: nobody approaches
            (stops if top >= 3 else yields).append([k, n])

    # --------------------------------------------------------- buildings
    buildings = []
    for e in els:
        t = e.get("tags", {})
        if e["type"] != "way" or "building" not in t or "geometry" not in e:
            continue
        pts = [proj(g["lat"], g["lon"]) for g in e["geometry"]]
        if len(pts) < 4:
            continue
        try:
            poly = Polygon(pts)
        except Exception:
            continue
        if not poly.is_valid:
            poly = poly.buffer(0)
            if poly.geom_type != "Polygon":
                continue
        if poly.area < 6 or not poly.intersects(area):
            continue
        poly = poly.simplify(0.35, preserve_topology=True)
        if poly.geom_type != "Polygon" or poly.area < 6:
            continue
        try:
            levels = float(t.get("building:levels", "0").split(";")[0])
        except ValueError:
            levels = 0
        kind = t.get("building", "yes")
        if levels <= 0:
            a = poly.area
            if kind in ("apartments", "commercial", "office", "hotel"):
                levels = 2 + random.randint(0, 2)
            elif a > 900:
                levels = random.choice([1, 2, 2, 3])
            elif a > 250:
                levels = random.choice([1, 1, 2])
            else:
                levels = 1
        h = levels * 3.1 + random.uniform(0.2, 0.9)
        ring, tri = triangulate(Polygon(ccw(list(poly.exterior.coords)[:-1])))
        if not tri:
            continue
        style = {
            "house": 1, "residential": 1, "apartments": 2, "commercial": 3,
            "retail": 3, "office": 4, "school": 5, "industrial": 6,
            "warehouse": 6, "church": 7, "hospital": 8,
        }.get(kind, 0)
        buildings.append(
            [dm(h), style, [c for p in ring for c in (dm(p[0]), dm(p[1]))], tri]
        )

    # ------------------------------------------------------- areas, coast
    areas = []
    kinds = {
        "grass": "grass", "park": "park", "garden": "park", "village_green": "grass",
        "greenfield": "grass", "pitch": "pitch", "sports_centre": "pitch",
        "cemetery": "grass", "beach": "sand", "water": "water",
        "swimming_pool": "pool", "industrial": "lot", "railway": "lot",
        "military": "lot", "construction": "sand", "commercial": "lot",
        "riverbank": "water", "wood": "park", "scrub": "grass",
        "port": "port", "harbour": "port",
    }
    coast = []
    rails = []
    for e in els:
        t = e.get("tags", {})
        if e["type"] != "way" or "geometry" not in e:
            continue
        pts = [proj(g["lat"], g["lon"]) for g in e["geometry"]]
        if t.get("natural") == "coastline":
            coast.append(LineString(pts))
            continue
        if t.get("railway") == "rail":
            ls = LineString(pts).intersection(keep)
            for part in getattr(ls, "geoms", [ls]):
                if part.geom_type == "LineString" and part.length > 5:
                    rails.append([c for p in simplify(list(part.coords), 0.4) for c in (dm(p[0]), dm(p[1]))])
            continue
        k = (kinds.get(t.get("leisure")) or kinds.get(t.get("natural")) or kinds.get(t.get("landuse"))
             or kinds.get(t.get("waterway")))
        if not k or len(pts) < 4:
            continue
        poly = Polygon(pts)
        if not poly.is_valid:
            poly = poly.buffer(0)
        poly = poly.intersection(keep)
        for part in getattr(poly, "geoms", [poly]):
            if part.geom_type != "Polygon" or part.area < 20:
                continue
            ring, tri = triangulate(Polygon(ccw(list(part.exterior.coords)[:-1])))
            if tri:
                areas.append([k, [c for p in ring for c in (dm(p[0]), dm(p[1]))], tri])

    # Sea: split the extended box with the coastline; the piece with fewer
    # buildings is water.
    sea = []
    world = area.buffer(1500, join_style=2)
    if coast:
        sea = sea_from_coast(coast, world)
    if coast and not sea:
        merged = linemerge(unary_union(coast))
        line = merged if merged.geom_type == "LineString" else max(merged.geoms, key=lambda g: g.length)
        # Extend the line ends so it crosses the whole world box.
        c = list(line.coords)

        def extend(p0, p1):
            dx, dz = p1[0] - p0[0], p1[1] - p0[1]
            ln = math.hypot(dx, dz) or 1
            return (p1[0] + dx / ln * 5000, p1[1] + dz / ln * 5000)

        c = [extend(c[1], c[0])] + c + [extend(c[-2], c[-1])]
        pieces = split(world, LineString(c))
        bpts = [Point(b[2][0] / 10, b[2][1] / 10) for b in buildings[::7]]

        def count(pc):
            return sum(1 for p in bpts if pc.contains(p))

        geoms = sorted(pieces.geoms, key=count)
        for part in [geoms[0]] if len(geoms) > 1 else []:
            part = part.simplify(1.0)
            ring, tri = triangulate(Polygon(ccw(list(part.exterior.coords)[:-1])))
            sea = [[c for p in ring for c in (dm(p[0]), dm(p[1]))], tri]

    # --------------------------------------------------------- trees, POIs
    trees = []
    for e in els:
        t = e.get("tags", {})
        if e["type"] == "node" and t.get("natural") == "tree":
            x, z = proj(e["lat"], e["lon"])
            if keep.contains(Point(x, z)):
                trees += [dm(x), dm(z)]

    pois = []
    for e in els:
        t = e.get("tags", {})
        if "amenity" not in t or "name" not in t:
            continue
        if e["type"] == "node":
            x, z = proj(e["lat"], e["lon"])
        elif "geometry" in e:
            g = e["geometry"]
            x, z = proj(sum(p["lat"] for p in g) / len(g), sum(p["lon"] for p in g) / len(g))
        else:
            continue
        if minx < x < maxx and minz < z < maxz:
            pois.append([t["name"], t["amenity"], dm(x), dm(z)])
    for e in els:
        t = e.get("tags", {})
        if t.get("railway") == "station" and "name" in t and e["type"] == "node":
            x, z = proj(e["lat"], e["lon"])
            pois.append(["Gare de " + t["name"], "station", dm(x), dm(z)])

    infill(buildings, edges, areas, sea, rails, area)

    import os

    if HOME:
        hx, hz = proj(*HOME)
    else:
        hx, hz = (minx + maxx) / 2, (minz + maxz) / 2
    tiles_meta = None
    if TILE > 0:
        stem = os.path.splitext(os.path.basename(dst))[0]
        tdir = os.path.join(os.path.dirname(os.path.abspath(dst)), stem)
        os.makedirs(tdir, exist_ok=True)
        for old in os.listdir(tdir):
            if old.endswith(".json"):
                os.remove(os.path.join(tdir, old))
        per = defaultdict(lambda: {"b": [], "t": []})

        def tkey(x_dm, z_dm):
            return f"{math.floor(x_dm / 10 / TILE)}_{math.floor(z_dm / 10 / TILE)}"

        for b in buildings:
            fl = b[2]
            cx = sum(fl[0::2]) / (len(fl) // 2)
            cz = sum(fl[1::2]) / (len(fl) // 2)
            per[tkey(cx, cz)]["b"].append(b)
        for i in range(0, len(trees), 2):
            per[tkey(trees[i], trees[i + 1])]["t"] += [trees[i], trees[i + 1]]
        for k, v in per.items():
            with open(os.path.join(tdir, k + ".json"), "w", encoding="utf8") as f:
                json.dump(v, f, separators=(",", ":"))
        tiles_meta = {"size": dm(TILE), "dir": f"assets/city/{stem}/", "keys": sorted(per)}
        print(f"tiles {len(per)} of {TILE:.0f} m in {tdir}")

    out = {
        "name": NAME,
        "attribution": "© OpenStreetMap contributors (ODbL)",
        "origin": [LAT0, LON0],
        "bounds": [dm(minx), dm(minz), dm(maxx), dm(maxz)],
        "nodes": [c for p in pos for c in (dm(p[0]), dm(p[1]))],
        "names": names,
        "edges": [
            [e["a"], e["b"], [c for p in e["p"][1:-1] for c in (dm(p[0]), dm(p[1]))],
             e["w"], e["rank"], e["n"], e["o"], e["r"], e["s"], e["v"], e["d"]]
            for e in edges
        ],
        "lights": sorted(lights),
        "lightSource": [lights[n] for n in sorted(lights)],
        "stops": stops,
        "yields": yields,
        "buildings": [] if tiles_meta else buildings,
        "areas": areas,
        "sea": sea,
        "rails": rails,
        "trees": [] if tiles_meta else trees,
        "pois": pois,
        "home": [dm(hx), dm(hz)],
    }
    if tiles_meta:
        out["tiles"] = tiles_meta
    with open(dst, "w", encoding="utf8") as f:
        json.dump(out, f, ensure_ascii=False, separators=(",", ":"))
    print(
        f"nodes {len(pos)}  edges {len(edges)} (ai {sum(e['d'] for e in edges)})  "
        f"lights {len(lights)} (osm {sum(1 for v in lights.values() if v == 'osm')})  "
        f"stops {len(stops)}  yields {len(yields)}  buildings {len(buildings)}  "
        f"areas {len(areas)}  sea {'yes' if sea else 'no'}  rails {len(rails)}  "
        f"trees {len(trees) // 2}  pois {len(pois)}  size {(maxx - minx):.0f}x{(maxz - minz):.0f} m"
    )


if __name__ == "__main__":
    if len(sys.argv) > 3:
        configure(
            tuple(float(v) for v in sys.argv[3].split(",")),
            sys.argv[4] if len(sys.argv) > 4 else NAME,
            float(sys.argv[5]) if len(sys.argv) > 5 else 0.0,
        )
    main(sys.argv[1], sys.argv[2])
