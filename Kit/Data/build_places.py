"""Builds the offline place list: every town over 500 people, and US national park outlines.

Towns come from GeoNames (CC BY 4.0, credit required). Park outlines come from the US National
Park Service. Needs only Python. Downloads about 20 MB into the folder you name.

    python3 Kit/Data/build_places.py /tmp/places
"""
import json
import math
import re
import sys
import urllib.parse
import urllib.request
import zipfile
import zlib
from pathlib import Path

GEONAMES = "https://download.geonames.org/export/dump/"
PARKS = ("https://services1.arcgis.com/fBc8EJBxQRMcHlei/arcgis/rest/services/"
         "NPS_Land_Resources_Division_Boundary_and_Tract_Data_Service/FeatureServer/2/query?")
OUT = Path(__file__).resolve().parent.parent / "Sources/Albums/Resources"
# Neighbourhoods and city districts, and places that are abandoned, historical or destroyed.
SKIP_TOWNS = {"PPLX", "PPLA5", "PPLQ", "PPLH", "PPLW", "PPLCH"}
# Paris, Lyon and Marseille districts are listed as if they were towns: "Paris 16 Passy".
DISTRICT = re.compile(r"(Paris|Lyon|Marseille) \d\d\b")
# Long thin units run through cities, and would swallow the towns along them.
SKIP_PARKS = {"National Wild & Scenic Rivers", "National Scenic Trails", "National Trails System", "Parkways",
              "National Rivers", "Affiliated Areas", "Other Designations"}
SKIP_UNITS = {"MISS"}  # Covers most of Minneapolis and St. Paul.
TOLERANCE = 0.002  # Degrees, about 200 m.


def fetch(url, path):
    if not path.exists():
        urllib.request.urlretrieve(url, path)
    return path


def deflate(text):
    packer = zlib.compressobj(9, zlib.DEFLATED, -15)
    return packer.compress(text.encode()) + packer.flush()


def simplify(points):
    """Douglas-Peucker, without recursion."""
    keep, stack = {0, len(points) - 1}, [(0, len(points) - 1)]
    while stack:
        a, b = stack.pop()
        (ax, ay), (bx, by) = points[a], points[b]
        length = math.hypot(bx - ax, by - ay)
        best, far = 0.0, None
        for i in range(a + 1, b):
            x, y = points[i]
            away = abs((bx - ax) * (ay - y) - (ax - x) * (by - ay)) / length if length else math.hypot(x - ax, y - ay)
            if away > best:
                best, far = away, i
        if far is not None and best > TOLERANCE:
            keep.add(far)
            stack += [(a, far), (far, b)]
    return [points[i] for i in sorted(keep)]


def main(folder):
    folder.mkdir(parents=True, exist_ok=True)
    OUT.mkdir(parents=True, exist_ok=True)
    regions = {}
    for line in fetch(GEONAMES + "admin1CodesASCII.txt", folder / "admin1.txt").read_text("utf8").splitlines():
        code, name, *_ = line.split("\t")
        regions[code] = name
    names, rows = {}, []
    with zipfile.ZipFile(fetch(GEONAMES + "cities500.zip", folder / "cities500.zip")) as z, z.open("cities500.txt") as f:
        for raw in f:
            r = raw.decode().rstrip("\n").split("\t")
            if r[7] in SKIP_TOWNS or DISTRICT.match(r[1]):
                continue
            region = names.setdefault(regions.get(f"{r[8]}.{r[10]}", ""), len(names))
            rows.append(f"{float(r[4]):.3f}\t{float(r[5]):.3f}\t{r[1]}\t{region}\t{r[8]}\t{r[14] or 0}")
    rows.sort()
    (OUT / "towns.bin").write_bytes(deflate("\t".join(names) + "\n" + "\n".join(rows)))

    query = {"where": "1=1", "outFields": "UNIT_CODE,UNIT_NAME,UNIT_TYPE,STATE", "outSR": 4326,
             "maxAllowableOffset": 0.001, "geometryPrecision": 4, "f": "geojson"}
    units = json.loads(fetch(PARKS + urllib.parse.urlencode(query), folder / "parks.json").read_text("utf8"))["features"]
    parks = []
    for unit in units:
        about, shape = unit["properties"], unit["geometry"]
        if not shape or about["UNIT_TYPE"] in SKIP_PARKS or about["UNIT_CODE"] in SKIP_UNITS:
            continue
        pieces = shape["coordinates"] if shape["type"] == "MultiPolygon" else [shape["coordinates"]]
        rings = [simplify([tuple(p[:2]) for p in ring]) for piece in pieces for ring in piece]
        rings = [r for r in rings if len(r) >= 4]
        if rings:
            outline = "|".join(";".join(f"{y:.4f},{x:.4f}" for x, y in r) for r in rings)
            parks.append(f"{about['UNIT_NAME']}\t{about['STATE'] or ''}\t{outline}")
    parks.sort()
    (OUT / "parks.bin").write_bytes(deflate("\n".join(parks)))
    print(len(rows), "towns", len(parks), "parks", [(p.name, p.stat().st_size) for p in sorted(OUT.glob("*.bin"))])


main(Path(sys.argv[1]))
