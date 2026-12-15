#!/usr/bin/env -S uv run --script
# /// script
# dependencies = ["pyproj"]
# ///
"""Cache open Statens vegvesen NVDB road links (NLOD) around the M1, in EPSG:5973."""

import gzip, json, math, os, urllib.parse, urllib.request
import pyproj

route = json.load(open("data/m1_route.json"))
lat, lon = route["origin"]["lat"], route["origin"]["lon"]
k = math.pi / 180 * 6371000
project = pyproj.Transformer.from_crs(4326, 25833, always_xy=True)
e, n = zip(*(project.transform(lon + x / (k * math.cos(math.radians(lat))), lat + y / k) for x, y in route["path"]))
bbox = [math.floor(min(e)) - 1000, math.floor(min(n)) - 1000, math.ceil(max(e)) + 1000, math.ceil(max(n)) + 1000]
url = "https://nvdbapiles.atlas.vegvesen.no/vegnett/api/v4/veglenkesekvenser/segmentert"
params = {"kartutsnitt": ",".join(map(str, bbox)), "antall": 1000}
links = []
while True:
    request = urllib.request.Request(url + "?" + urllib.parse.urlencode(params), headers={"X-Client": "julebord-buss"})
    with urllib.request.urlopen(request, timeout=90) as f:
        page = json.load(f)
    for link in page["objekter"]:
        links.append(
            [
                link["referanse"],
                link["typeVeg"],
                link.get("feltoversikt", []),
                link.get("adresse", {}).get("navn", ""),
                link["geometri"]["wkt"],
            ]
        )
    print(len(links), "links", flush=True)
    if not page["metadata"]["returnert"] or not page["metadata"].get("neste"):
        break
    params["start"] = page["metadata"]["neste"]["start"]
out = "data/nvdb.json.gz"
with gzip.open(out + ".tmp", "wt") as f:
    json.dump(links, f, ensure_ascii=False, separators=(",", ":"))
os.replace(out + ".tmp", out)
