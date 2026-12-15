#!/usr/bin/env -S uv run --script
# /// script
# dependencies = ["shapely>=2.1", "numpy", "pyproj", "scipy", "pillow", "requests"]
# ///
"""M1 street survey, Statens vegvesen Vegbilder (NLOD). No URLs in the published index."""
import argparse
import json
import math
import time
from pathlib import Path

import requests

CACHE = Path("data/street")
CACHE.mkdir(parents=True, exist_ok=True)
WFS = "https://ogckart-sn1.atlas.vegvesen.no/vegbilder_1_0/ows"
session = requests.Session()
session.headers["User-Agent"] = "M1-city-survey/1.0"


def get(url, **kw):
    for delay in (0.45, 2, 8, 30):
        time.sleep(delay)
        try:
            response = session.get(url, timeout=90, **kw)
            if response.status_code == 404:
                raise RuntimeError("Missing photograph")
            if response.ok:
                return response
            print("HTTP", response.status_code, flush=True)
        except requests.RequestException as e:
            print(type(e).__name__, flush=True)
    raise RuntimeError("Vegbilder request failed")


def index(year):
    file = CACHE / f"{year}.json"
    if file.exists() and time.time() - file.stat().st_mtime < 7200:
        return json.loads(file.read_text())
    rows = []
    while True:
        page = get(WFS, params=dict(service="WFS", version="2.0.0", request="GetFeature",
                    typeNames=f"vegbilder_1_0:Vegbilder_{year}", outputFormat="application/json",
                    srsName="EPSG:4326", count=2000, startIndex=len(rows),
                    bbox="58.123,7.954,58.181,8.139,urn:ogc:def:crs:EPSG::4326")).json()
        rows.extend(page["features"])
        print(year, len(rows), page["numberMatched"], flush=True)
        if len(rows) >= page["numberMatched"] or not page["features"]:
            break
    file.write_text(json.dumps(rows))
    return rows


def stations():
    from city_data import OSM, ROUTE, ROAD_WIDTH, route, line_of
    from collections import Counter
    from shapely import Point

    marks = {float(m): "sample" for m in range(0, math.ceil(route.length), 50)}
    # Vertices with at least three incident road segments (including T junctions).
    degree = Counter()
    for way in OSM:
        if way["tags"].get("highway") in ROAD_WIDTH:
            line = line_of(way.get("geometry", []))
            degree.update(line[:-1])
            degree.update(line[1:])
    for xy, n in degree.items():
        if n >= 3 and (p := Point(xy)).distance(route) <= 10:
            marks[round(route.project(p), 1)] = "junction"
    for stop in ROUTE["stops"]:
        marks[stop["along_m"]] = stop["name"]
    return sorted(marks.items())


def select(features):
    from city_data import route, xy
    from scipy.spatial import cKDTree
    import numpy as np

    samples = np.arange(0, route.length, 1)
    path = np.array([p.coords[0] for p in route.interpolate(samples)])
    tree = cKDTree(path)
    cameras = []
    for f in features:
        p = f["properties"]
        if not p["URL"] or p["RETNING"] is None or p.get("BILDETYPE", "Planar") != "Planar":
            continue
        lon, lat = f["geometry"]["coordinates"][:2]
        x, y = xy(dict(lon=lon, lat=lat))
        cameras.append(dict(id=f["id"], lon=lon, lat=lat, east=round(x, 2), north=round(y, 2),
                            heading=round(p["RETNING"], 2), date=p["TIDSPUNKT"][:10]))
    d, along = tree.query([(c["east"], c["north"]) for c in cameras])
    h = np.array([c["heading"] for c in cameras])
    age = np.array([2026-int(c["date"][:4]) for c in cameras])
    elevated = np.array(["_EV00018_" in c["id"] for c in cameras]) & (along > 3100) & (along < 3580)
    matches = []
    photos = {}
    for s, kind in stations():
        reach = 22 if kind not in ("sample", "junction") else 7
        dx, dy = path[min(len(path)-1, round(s)+reach)] - path[max(0, round(s)-reach)]
        row = dict(m=s, kind=kind)
        for key, direction in (("out", 1), ("back", -1)):
            diff = (h - math.degrees(math.atan2(dx*direction, dy*direction)) + 180) % 360 - 180
            # Prefer the approach side of the stop, near the correct carriageway.
            advance = direction * (s-along)
            valid = ~elevated & (d < 21) & (abs(diff) < 38) & (advance >= -23) & (advance <= 38)
            score = abs(advance-10)*0.6 + d*2 + abs(diff)*0.36 + age*5
            if not valid.any():
                row[key] = None
                continue
            i = np.argmin(np.where(valid, score, np.inf))
            c = cameras[i]
            row[key] = c["id"]
            photos[c["id"]] = dict(c, m=int(along[i]), offset=round(float(d[i]), 1))
        matches.append(row)
    return matches, photos


def download(photos, features):
    from PIL import Image
    from io import BytesIO

    urls = {f["id"]: f["properties"]["URL"] for f in features}
    for i, k in enumerate(photos):
        file = CACHE / (k + ".jpg")
        if file.exists():
            continue
        try:
            data = get(urls[k]).content
            Image.open(BytesIO(data)).verify()
            file.write_bytes(data)
            if i % 10 == 0:
                print(i, len(photos), photos[k]["m"], flush=True)
        except (RuntimeError, KeyError, OSError):
            print("missing", k, flush=True)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--years", type=int, nargs="+", default=list(range(2025, 2018, -1)))
    parser.add_argument("--match", action="store_true", help="make a new selection from the WFS")
    parser.add_argument("--download", action="store_true")
    args = parser.parse_args()
    target = Path("tools/survey.json")
    features = [f for year in args.years for f in index(year)]
    if args.match:
        matches, photos = select(features)
        target.write_text(json.dumps(dict(matches=matches, photos=list(photos.values())), ensure_ascii=False, indent=1)+"\n")
        print("samples", len(matches), "photographs", len(photos), flush=True)
    if args.download:
        download({p["id"]:p for p in json.loads(target.read_text())["photos"]}, features)
