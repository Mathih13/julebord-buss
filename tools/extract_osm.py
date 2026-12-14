#!/usr/bin/env -S uv run --script
# /// script
# dependencies = ["osmium"]
# ///
"""Cut the map around data/m1_route.json out of a Geofabrik .osm.pbf into data/kristiansand.osm.json.

Usage: tools/extract_osm.py <norway-latest.osm.pbf>   (run from the repo root)
Output matches Overpass `out geom`, so tools/build_city.py reads either.
"""
import json, math, os, sys
import osmium

MARGIN = 1000  # metres of map beyond the route
pbf = sys.argv[1]
route = json.load(open("data/m1_route.json"))
lat0, lon0 = route["origin"]["lat"], route["origin"]["lon"]
K = math.pi / 180 * 6371000
xs, ys = [p[0] for p in route["path"]], [p[1] for p in route["path"]]
W = lon0 + (min(xs) - MARGIN) / (K * math.cos(lat0 * math.pi / 180))
E = lon0 + (max(xs) + MARGIN) / (K * math.cos(lat0 * math.pi / 180))
S, N = lat0 + (min(ys) - MARGIN) / K, lat0 + (max(ys) + MARGIN) / K
print(f"bbox {S:.4f},{W:.4f},{N:.4f},{E:.4f}", flush=True)


def wanted(tags):
    return ("highway" in tags or "building" in tags or tags.get("natural") in ("water", "coastline")
            or tags.get("man_made") in ("pier", "breakwater"))


class Relations(osmium.SimpleHandler):
    def __init__(self):
        super().__init__()
        self.found, self.members = [], set()

    def relation(self, r):
        tags = dict(r.tags)
        if "building" in tags or tags.get("natural") == "water":
            m = [(x.ref, x.role) for x in r.members if x.type == "w"]
            self.found.append((r.id, tags, m))
            self.members.update(ref for ref, _ in m)


class Ways(osmium.SimpleHandler):
    def __init__(self, members):
        super().__init__()
        self.members, self.ways, self.geometry = members, [], {}

    def way(self, w):
        tags = dict(w.tags)
        keep, member = wanted(tags), w.id in self.members
        if not keep and not member:
            return
        try:
            points = [{"lat": n.location.lat, "lon": n.location.lon} for n in w.nodes]
        except osmium.InvalidLocationError:
            return
        if not any(S <= p["lat"] <= N and W <= p["lon"] <= E for p in points):
            return
        if member:
            self.geometry[w.id] = points
        if keep:
            self.ways.append({"type": "way", "id": w.id, "tags": tags, "nodes": [n.ref for n in w.nodes], "geometry": points})


rel = Relations()
rel.apply_file(pbf)
print(len(rel.found), "relations", flush=True)
ways = Ways(rel.members)
ways.apply_file(pbf, locations=True, idx="flex_mem")
relations = []
for rid, tags, members in rel.found:
    found = [{"type": "way", "ref": ref, "role": role, "geometry": ways.geometry[ref]} for ref, role in members if ref in ways.geometry]
    if found:
        relations.append({"type": "relation", "id": rid, "tags": tags, "members": found})
json.dump({"elements": ways.ways + relations}, open("data/kristiansand.osm.json", "w"), separators=(",", ":"))
print(f"{len(ways.ways)} ways, {len(relations)} relations, {os.path.getsize('data/kristiansand.osm.json') // 1000000} MB")
