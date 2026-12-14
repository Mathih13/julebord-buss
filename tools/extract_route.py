#!/usr/bin/env python3
"""Cut a stretch of a GTFS line out of the Entur feed and write it in local metres.

Usage: extract_route.py <gtfs.zip> <line> <headsign-prefix> <from-stop> <to-stop> <out.json>
Game space: x = east, y = north, metres from <from-stop>.
"""
import collections, csv, io, json, math, sys, zipfile

gtfs, line, headsign, from_stop, to_stop, out = sys.argv[1:7]
z = zipfile.ZipFile(gtfs)
rows = lambda n: csv.DictReader(io.TextIOWrapper(z.open(n), "utf-8-sig"))

route_ids = {r["route_id"] for r in rows("routes.txt") if r["route_short_name"] == line}
trips = {r["trip_id"]: r for r in rows("trips.txt")
         if r["route_id"] in route_ids and r["trip_headsign"].startswith(headsign)}
stops = {r["stop_id"]: r for r in rows("stops.txt")}

times = collections.defaultdict(list)
for r in rows("stop_times.txt"):
    if r["trip_id"] in trips:
        times[r["trip_id"]].append((int(r["stop_sequence"]), r["stop_id"]))
# The most common stop pattern is the regular service.
pattern, count = collections.Counter(
    (trips[t]["shape_id"], tuple(s for _, s in sorted(v))) for t, v in times.items()
).most_common(1)[0]
shape_id, stop_ids = pattern

shape = sorted((int(r["shape_pt_sequence"]), float(r["shape_pt_lat"]), float(r["shape_pt_lon"]))
               for r in rows("shapes.txt") if r["shape_id"] == shape_id)

origin = next(s for s in stop_ids if stops[s]["stop_name"] == from_stop)
lat0, lon0 = float(stops[origin]["stop_lat"]), float(stops[origin]["stop_lon"])
K = math.pi / 180 * 6371000
xy = lambda la, lo: ((lo - lon0) * K * math.cos(lat0 * math.pi / 180), (la - lat0) * K)
pts = [xy(la, lo) for _, la, lo in shape]

# Walk the stops in order, so a stop served twice maps to the right pass.
idx, at = [], 0
for s in stop_ids:
    p = xy(float(stops[s]["stop_lat"]), float(stops[s]["stop_lon"]))
    near = lambda i: math.dist(pts[i], p)
    # Search forward only, in a window that cannot jump to a later pass.
    best = min(range(at, len(pts)), key=lambda i: near(i) + (i - at) * 0.02)
    idx.append(best); at = best

names = [stops[s]["stop_name"] for s in stop_ids]
start = names.index(from_stop)
last = names.index(to_stop, start + 1)  # ValueError = the line does not reach it
a, b = idx[start], idx[last]
loop = pts[a:b + 1]
seg = [math.dist(loop[i], loop[i + 1]) for i in range(len(loop) - 1)]
cum = [0.0]
for d in seg: cum.append(cum[-1] + d)
stations = [{"name": names[i], "stop_id": stop_ids[i], "along_m": round(cum[idx[i] - a], 1),
             "x": round(pts[idx[i]][0], 1), "y": round(pts[idx[i]][1], 1),
             "snap_m": round(math.dist(pts[idx[i]], xy(float(stops[stop_ids[i]]["stop_lat"]),
                                                       float(stops[stop_ids[i]]["stop_lon"]))), 1)}
            for i in range(start, last + 1)]
assert [s["along_m"] for s in stations] == sorted(s["along_m"] for s in stations)
json.dump({"line": line, "headsign": trips[next(iter(trips))]["trip_headsign"], "trips_in_feed": count,
           "origin": {"lat": lat0, "lon": lon0}, "length_m": round(cum[-1], 1),
           "stops": stations, "path": [[round(x, 1), round(y, 1)] for x, y in loop]},
          open(out, "w"), ensure_ascii=False, indent=1)
