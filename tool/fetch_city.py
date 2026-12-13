"""Downloads OpenStreetMap data for the game's cities and converts it.

Usage:
    python tool/fetch_city.py            # every city missing from assets/city
    python tool/fetch_city.py kinshasa   # one city (re-downloads)

Any city in the world works: add an entry to CITIES (a bounding box of about
2.5 x 3 km around the centre) and run the script. A whole city (TILED entries,
e.g. Pointe-Noire) is downloaded in several pieces and split into tiles of
TILED[id] metres that the game loads around the car. Map data (c) OpenStreetMap
contributors, ODbL 1.0.
"""

import json
import math
import os
import sys
import time
import urllib.parse
import urllib.request

import osm_to_city

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)

# id: (south, west, north, east, display name). Keep in sync with
# lib/world/regions.dart.
CITIES = {
    # Centre-ville, the Port Autonome, the Côte Sauvage, Tié-Tié and
    # Mvoumvou (about 7.8 x 7.2 km), loaded in tiles around the car.
    "pointe_noire": (-4.820, 11.815, -4.755, 11.885, "Pointe-Noire"),
    "brazzaville": (-4.279, 15.270, -4.257, 15.298, "Brazzaville — Centre-ville"),
    "dolisie": (-4.210, 12.653, -4.188, 12.681, "Dolisie — Centre"),
    "kinkala": (-4.371, 14.749, -4.351, 14.771, "Kinkala (Pool)"),
    "kinshasa": (-4.322, 15.292, -4.300, 15.320, "Kinshasa — Gombe"),
    "lubumbashi": (-11.675, 27.466, -11.653, 27.494, "Lubumbashi — Centre"),
    "matadi": (-5.833, 13.442, -5.811, 13.468, "Matadi — Centre"),
}

# Whole cities: tile size in metres, and where drives start (lat, lon).
TILED = {"pointe_noire": 400.0}
HOME = {"pointe_noire": (-4.7965, 11.8495)}  # centre-ville (Lumumba)

# Largest piece downloaded in one request, in degrees.
PIECE = 0.045

QUERY = """[out:json][timeout:180][bbox:{s},{w},{n},{e}];
(
 way["highway"~"^(motorway|trunk|primary|secondary|tertiary|unclassified|residential|living_street|service|motorway_link|trunk_link|primary_link|secondary_link|tertiary_link|road)$"];
 way["building"];
 node["highway"~"traffic_signals|stop|give_way|crossing"];
 way["natural"~"coastline|water|beach|wood|scrub"];
 way["waterway"="riverbank"];
 way["landuse"];
 way["leisure"~"park|pitch|garden"];
 way["railway"="rail"];
 node["natural"="tree"];
 node["amenity"]["name"];
 way["amenity"]["name"];
);
out geom qt;
"""

SERVERS = [
    "https://overpass-api.de/api/interpreter",
    "https://overpass.private.coffee/api/interpreter",
    "https://maps.mail.ru/osm/tools/overpass/api/interpreter",
    "https://overpass.kumi.systems/api/interpreter",
]


def download(cid, box):
    """Downloads [box], in several pieces when it is big, merged by OSM id."""
    s, w, n, e, _ = box
    ny = max(1, math.ceil((n - s) / PIECE))
    nx = max(1, math.ceil((e - w) / PIECE))
    if nx * ny == 1:
        return _download_piece(cid, s, w, n, e, os.path.join(HERE, "osm", f"{cid}.osm.json"))
    merged, seen = [], set()
    for iy in range(ny):
        for ix in range(nx):
            ps, pn = s + (n - s) * iy / ny, s + (n - s) * (iy + 1) / ny
            pw, pe = w + (e - w) * ix / nx, w + (e - w) * (ix + 1) / nx
            part = os.path.join(HERE, "osm", f"{cid}.part{iy}_{ix}.osm.json")
            if not os.path.exists(part):
                print(f"  {cid}: piece {iy * nx + ix + 1}/{nx * ny}")
                _download_piece(cid, ps, pw, pn, pe, part)
            for el in json.load(open(part, encoding="utf8"))["elements"]:
                k = (el["type"], el["id"])
                if k not in seen:
                    seen.add(k)
                    merged.append(el)
    path = os.path.join(HERE, "osm", f"{cid}.osm.json")
    with open(path, "w", encoding="utf8") as f:
        json.dump({"elements": merged}, f)
    for iy in range(ny):
        for ix in range(nx):
            os.remove(os.path.join(HERE, "osm", f"{cid}.part{iy}_{ix}.osm.json"))
    print(f"  {cid}: {len(merged)} OSM elements")
    return path


def _download_piece(cid, s, w, n, e, path):
    q = QUERY.format(s=s, w=w, n=n, e=e)
    data = urllib.parse.urlencode({"data": q}).encode()
    last = None
    for attempt in range(10):
        url = SERVERS[attempt % len(SERVERS)]
        try:
            req = urllib.request.Request(url, data=data, headers={"User-Agent": "city-map-builder/1.0"})
            with urllib.request.urlopen(req, timeout=240) as r:
                raw = r.read()
            json.loads(raw)
            with open(path, "wb") as f:
                f.write(raw)
            return path
        except Exception as ex:  # noqa: BLE001
            last = ex
            print(f"  {cid}: {url} failed ({ex}), retrying")
            time.sleep(min(300, 20 * 2 ** min(attempt, 4)))
    raise RuntimeError(f"{cid}: download failed: {last}")


def main(ids):
    for cid in ids:
        box = CITIES[cid]
        dst = os.path.join(ROOT, "assets", "city", f"{cid}.json")
        src = os.path.join(HERE, "osm", f"{cid}.osm.json")
        if not os.path.exists(src) or len(sys.argv) > 1:
            print(f"{cid}: downloading")
            src = download(cid, box)
        print(f"{cid}: converting")
        osm_to_city.configure(box[:4], box[4], TILED.get(cid, 0.0), HOME.get(cid))
        osm_to_city.main(src, dst)


if __name__ == "__main__":
    wanted = sys.argv[1:] or [c for c in CITIES if not os.path.exists(os.path.join(ROOT, "assets", "city", f"{c}.json"))]
    main(wanted)
