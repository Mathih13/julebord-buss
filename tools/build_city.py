#!/usr/bin/env -S uv run --script
# /// script
# dependencies = ["shapely>=2.1", "trimesh", "numpy", "pyproj", "scipy", "pillow"]
# ///
"""OSM + Kartverket laser heights + M1 route -> game/assets/city.glb and game/data/route.json.

Run from the repo root: tools/build_city.py
glTF axes: x = east, y = up, z = south. Node suffixes -col / -colonly make Godot build collision.
Heights are metres above sea level. Roads ride a smoothed copy of the terrain. Bridges and tunnels on the
route ("spans") ignore the terrain: their height runs straight between the two ends.
"""
import collections, glob, hashlib, json, math, os
import numpy as np, pyproj, shapely, trimesh
from PIL import Image, ImageDraw
from scipy import ndimage
from shapely.geometry import LineString, Polygon, Point, box
from shapely.ops import polygonize, split, unary_union

ROUTE = json.load(open("data/m1_route.json"))
OSM = json.load(open("data/kristiansand.osm.json"))["elements"]
PLAY_WIDTH = 350  # Metres either side of the route the bus may reach.
BUILDING_WIDTH = 450  # Metres either side of the route that get buildings.
MAP_WIDTH = 900  # Metres of land and road drawn either side.
CHUNK = 1000  # Metres per chunk, so Godot can skip what the camera cannot see.
ROUTE_CLEARANCE = 3.0  # Buildings closer than this to the route are dropped.
ITEM_SPACING = 170  # Metres between course items.
STOP_GAP = 45  # Metres an item keeps from a stop.
ROAD_WIDTH = {"motorway": 16, "trunk": 14, "primary": 13, "secondary": 12, "tertiary": 11, "motorway_link": 9,
              "trunk_link": 9, "primary_link": 9, "secondary_link": 9, "unclassified": 10, "residential": 9,
              "pedestrian": 8, "living_street": 8, "service": 5}
WALLS = [(0.93, 0.91, 0.86), (0.90, 0.87, 0.80), (0.72, 0.36, 0.28), (0.80, 0.68, 0.48), (0.62, 0.66, 0.70),
         (0.56, 0.27, 0.22), (0.95, 0.94, 0.92)]
ROOF, SNOW, ROAD, WATER = (0.90, 0.93, 0.97), (0.86, 0.90, 0.95), (0.27, 0.29, 0.33), (0.08, 0.20, 0.30)
MIN_RISE = 1.0  # Metres. A gable lower than this is treated as a flat roof.
GABLE_GAIN = 0.8  # A gable must cut the flat roof's error to this fraction to be chosen.
MAX_GABLE_AREA = 1200  # Square metres. Larger roofs are too complex for one ridge.
TREE_WIDTH = 320  # Metres either side of the route that get trees.
TREE_SPACING = 8.0
CELL = 4  # Metres per cell of the height grids.
GRID = 12  # Metres per terrain mesh cell.
ROAD_EDGE = 13.0  # Longest road triangle edge, so roads follow the terrain.
ROAD_BLEND = 14.0  # Metres over which terrain eases into the road height.
PATH_STEP = 10.0  # Metres between route height samples.
SPAN_MARGIN = 20  # Metres added to each end of a bridge or tunnel.
SPAN_MERGE = 40  # Spans closer than this become one.
MIN_TUNNEL = 60  # Metres. Shorter "tunnels" are mostly underpasses next to the route.
DECK_WIDTH = 13.0
TUNNEL_WIDTH = 18.0
TUNNEL_HEIGHT = 7.0
PORTAL_CUT = 60  # Metres of open cutting at each tunnel mouth.
CUT_WIDTH = 20  # Metres either side of the route that a cutting clears.
PATTERN = ["cones", "coffee", "car", "ramp", "nisse", "snow", "clock", "car", "ramp", "cones", "double", "nisse", "snow", "car"]

lat0, lon0 = ROUTE["origin"]["lat"], ROUTE["origin"]["lon"]
K = math.pi / 180 * 6371000
xy = lambda g: ((g["lon"] - lon0) * K * math.cos(lat0 * math.pi / 180), (g["lat"] - lat0) * K)
line_of = lambda geom: [xy(g) for g in geom if g]

path = ROUTE["path"]
route = LineString(path)
play_area = route.buffer(PLAY_WIDTH)
building_area = route.buffer(BUILDING_WIDTH)
shapely.prepare(building_area)
map_area = route.buffer(MAP_WIDTH)
area = box(*map_area.bounds).buffer(50, join_style="mitre")


def polygons_of(e):
    """Polygons of a closed way or a multipolygon relation."""
    if e["type"] == "way":
        ring = line_of(e.get("geometry", []))
        return [Polygon(ring).buffer(0)] if len(ring) >= 4 and ring[0] == ring[-1] else []
    lines = lambda role: [LineString(line_of(m["geometry"])) for m in e.get("members", [])
                          if m.get("role") == role and len(m.get("geometry", [])) >= 2]
    outer = unary_union(list(polygonize(unary_union(lines("outer"))))) if lines("outer") else Polygon()
    inner = unary_union(list(polygonize(unary_union(lines("inner"))))) if lines("inner") else Polygon()
    return [outer.difference(inner).buffer(0)]


def parts(g):
    return [p for p in getattr(g, "geoms", [g]) if isinstance(p, Polygon) and not p.is_empty]


def land_polygon():
    """Split the area along the coastline. OSM keeps land on the left of a coastline way."""
    coast = [line_of(e["geometry"]) for e in OSM if e.get("tags", {}).get("natural") == "coastline"]
    faces = list(polygonize(unary_union([LineString(c) for c in coast] + [area.boundary])))
    faces = [f for f in faces if area.contains(f.representative_point())]
    left, right = [], []
    for c in coast:
        for (ax, ay), (bx, by) in zip(c, c[1:]):
            n = math.hypot(bx - ax, by - ay)
            if n >= 1:
                mx, my, nx, ny = (ax + bx) / 2, (ay + by) / 2, -(by - ay) / n, (bx - ax) / n
                left.append((mx + nx * .4, my + ny * .4))
                right.append((mx - nx * .4, my - ny * .4))
    left, right = np.array(left), np.array(right)
    land = []
    for f in faces:
        votes = shapely.contains_xy(f, left[:, 0], left[:, 1]).sum() - shapely.contains_xy(f, right[:, 0], right[:, 1]).sum()
        if votes >= 0:
            land.append(f)
    return unary_union(land)


class Laser:
    """Height above ground from Kartverket's 1 m models. Tiles are in UTM 33, the game is in local metres."""
    def __init__(self):
        self.tiles = {}
        for f in glob.glob("data/elevation/*.npz"):
            e, n = os.path.basename(f)[:-4].split("_")
            data = np.load(f)
            self.tiles[(int(e), int(n))] = (data["height"], data["ground"])
        self.size = next(iter(self.tiles.values()))[0].shape[0]
        self.to_utm = pyproj.Transformer.from_crs(4326, 25833, always_xy=True)

    def height(self, x, y):
        return self.sample(x, y, 0)

    def ground(self, x, y):
        return self.sample(x, y, 1)

    def sample(self, x, y, band):
        lon = lon0 + np.asarray(x) / (K * math.cos(lat0 * math.pi / 180))
        lat = lat0 + np.asarray(y) / K
        e, n = self.to_utm.transform(lon, lat)
        out = np.full(e.shape, np.nan, dtype=np.float32)
        te, tn = (e // self.size).astype(int) * self.size, (n // self.size).astype(int) * self.size
        for key in set(zip(te.tolist(), tn.tolist())):
            if key not in self.tiles:
                continue
            tile = self.tiles[key][band]
            m = (te == key[0]) & (tn == key[1])
            row = np.clip(self.size - 1 - (n[m] - key[1]).astype(int), 0, self.size - 1)  # Row 0 is the north edge.
            out[m] = tile[row, (e[m] - key[0]).astype(int)]
        return out


def fit_roof(poly):
    """Best roof for a footprint: {'eave', 'ridge', 'centre', 'along', 'half'}, flat when eave == ridge. None if unseen."""
    inner = poly.buffer(-0.8)
    inner = poly if inner.is_empty else inner
    a, b, c, d = inner.bounds
    gx, gy = np.meshgrid(np.arange(a, c + 1), np.arange(b, d + 1))
    keep = shapely.contains_xy(inner, gx.ravel(), gy.ravel())
    px, py = gx.ravel()[keep], gy.ravel()[keep]
    if len(px) < 6:
        return None
    h = laser.height(px, py)
    ok = np.isfinite(h)
    px, py, h = px[ok], py[ok], h[ok].astype(float)
    if len(h) < 6 or np.median(h) < 2.0:  # The laser sees no building here, so it may be newer than the scan.
        return None
    flat = float(np.percentile(h, 75))
    flat_error = float(np.std(h - np.median(h)))
    best = {"eave": flat, "ridge": flat}
    if poly.area > MAX_GABLE_AREA:
        return best
    corners = np.array(poly.minimum_rotated_rectangle.exterior.coords)[:4]
    centre = corners.mean(axis=0)
    outline = np.array(poly.exterior.coords)
    best_error = flat_error * GABLE_GAIN
    for edge in (corners[1] - corners[0], corners[2] - corners[1]):
        along = edge / np.linalg.norm(edge)
        across = np.array([-along[1], along[0]])
        half = float(np.abs((outline - centre) @ across).max())
        if half < 2.0:
            continue
        t = 1 - np.abs((np.column_stack([px, py]) - centre) @ across) / half
        (rise, eave), *_ = np.linalg.lstsq(np.column_stack([t, np.ones_like(t)]), h, rcond=None)
        error = float(np.sqrt(np.mean((h - eave - rise * t) ** 2)))
        if rise >= MIN_RISE and eave >= 2.0 and error < best_error:
            best_error = error
            best = {"eave": float(eave), "ridge": float(eave + rise), "centre": centre, "along": along, "half": half}
    return best


def flip_up(tris):
    n = np.cross(tris[:, 1] - tris[:, 0], tris[:, 2] - tris[:, 0])
    down = n[:, 1] < 0
    tris = tris.copy()
    tris[down, 1], tris[down, 2] = tris[down, 2].copy(), tris[down, 1].copy()
    return tris


def subdivide(tris, longest):
    """Split (n, 3, 2) triangles along their longest edge until no edge exceeds `longest`."""
    done = []
    while len(tris):
        edges = np.stack([np.linalg.norm(tris[:, (i + 1) % 3] - tris[:, i], axis=1) for i in range(3)], axis=1)
        need = edges.max(axis=1) > longest
        done.append(tris[~need])
        t, k = tris[need], edges[need].argmax(axis=1)
        rows = np.arange(len(t))
        p, q, r = t[rows, k], t[rows, (k + 1) % 3], t[rows, (k + 2) % 3]
        m = (p + q) / 2
        tris = np.concatenate([np.stack([p, m, r], axis=1), np.stack([m, q, r], axis=1)])
    return np.concatenate(done)


class Mesh:
    """Flat-shaded triangle soup. Vertices stay unshared so Godot keeps hard edges."""
    def __init__(self):
        self.v, self.c, self.bulk_v, self.bulk_c = [], [], [], []

    def tri(self, a, b, c, colour, facing):
        n = np.cross(np.subtract(b, a), np.subtract(c, a))
        self.v += [a, b, c] if np.dot(n, facing) >= 0 else [a, c, b]
        self.c += [colour] * 3

    def flat(self, poly, y, colour):
        for t in shapely.constrained_delaunay_triangles(poly).geoms:
            a, b, c = list(t.exterior.coords)[:3]
            self.tri((a[0], y, -a[1]), (b[0], y, -b[1]), (c[0], y, -c[1]), colour, (0, 1, 0))

    def wall(self, a, b, bottom_a, bottom_b, top_a, top_b, colour, outward):
        p = [(a[0], bottom_a, -a[1]), (b[0], bottom_b, -b[1]), (b[0], top_b, -b[1]), (a[0], top_a, -a[1])]
        self.tri(p[0], p[1], p[2], colour, outward)
        self.tri(p[0], p[2], p[3], colour, outward)

    def extrude(self, poly, bottom, top, colour, skip=lambda a, b: False):
        """Walls from bottom(x, y) to top(x, y). skip() leaves out edges that are inside a split building."""
        # Holes face the other way. Compare by position: shapely makes a new object per access.
        for sign, ring in [(1, poly.exterior)] + [(-1, r) for r in poly.interiors]:
            pts = list(shapely.geometry.polygon.orient(Polygon(ring)).exterior.coords)
            for a, b in zip(pts, pts[1:]):
                if not skip(a, b):
                    # Right of a CCW ring is outside. World z is -y.
                    self.wall(a, b, bottom(*a), bottom(*b), top(*a), top(*b), colour, (sign * (b[1] - a[1]), 0, sign * (b[0] - a[0])))

    def roof(self, poly, top, colour):
        for t in shapely.constrained_delaunay_triangles(poly).geoms:
            a, b, c = list(t.exterior.coords)[:3]
            self.tri((a[0], top(*a), -a[1]), (b[0], top(*b), -b[1]), (c[0], top(*c), -c[1]), colour, (0, 1, 0))

    def building(self, poly, roof, colour, base, lift):
        """base is where the walls start, under the lowest ground. lift is the ground height the roof stands on."""
        eave, ridge = roof["eave"] + lift, roof["ridge"] + lift
        floor = lambda x, y: base
        if ridge <= eave:
            self.extrude(poly, floor, lambda x, y: eave, colour)
            self.roof(poly, lambda x, y: eave, ROOF)
            return "flat"
        centre, along, half = roof["centre"], roof["along"], roof["half"]
        across = np.array([-along[1], along[0]])
        off = lambda x, y: abs((x - centre[0]) * across[0] + (y - centre[1]) * across[1])
        top = lambda x, y: eave + (ridge - eave) * max(0.0, 1 - off(x, y) / half)
        reach = half + poly.length
        cut = LineString([centre - along * reach, centre + along * reach])
        halves = [g for g in split(poly, cut).geoms if isinstance(g, Polygon)]
        on_ridge = lambda a, b: off(*a) < 0.01 and off(*b) < 0.01
        for part in halves:
            self.extrude(part, floor, top, colour, on_ridge)
            self.roof(part, top, ROOF)
        return "gabled"

    def bulk(self, tris, colours):
        """Add (n, 3, 3) triangles in world axes with (n, 3, 3) colours, turned to face up."""
        self.bulk_v.append(flip_up(tris))
        self.bulk_c.append(colours)

    def trimesh(self):
        v = [np.array(self.v, dtype=np.float32).reshape(-1, 3)] + [b.reshape(-1, 3).astype(np.float32) for b in self.bulk_v]
        c = [np.array(self.c, dtype=np.float32).reshape(-1, 3)] + [b.reshape(-1, 3).astype(np.float32) for b in self.bulk_c]
        v, c = np.concatenate(v), (np.concatenate(c) * 255).astype(np.uint8)
        return trimesh.Trimesh(v, np.arange(len(v)).reshape(-1, 3), vertex_colors=c, process=False)

    def triangles(self):
        return (len(self.v) + sum(len(b) * 3 for b in self.bulk_v)) // 3


cell_of = lambda x, y: (int(x // CHUNK), int(y // CHUNK))
chunks = lambda: collections.defaultdict(Mesh)

water = unary_union([q for e in OSM if e.get("tags", {}).get("natural") == "water" for q in polygons_of(e)])
land = land_polygon().difference(water)
print(f"land {land.area / 1e6:.1f} km2 of {area.area / 1e6:.1f} km2", flush=True)
laser = Laser()

gx0, gy0, gx1, gy1 = area.bounds
columns, rows = int((gx1 - gx0) / CELL) + 2, int((gy1 - gy0) / CELL) + 2
gxs, gys = np.meshgrid(gx0 + np.arange(columns) * CELL, gy0 + np.arange(rows) * CELL)
dtm = laser.ground(gxs.ravel(), gys.ravel()).reshape(rows, columns)
gaps = ~np.isfinite(dtm)
dtm = dtm[tuple(ndimage.distance_transform_edt(gaps, return_distances=False, return_indices=True))]  # Nearest known height.
print(f"height grid {columns}x{rows}, {gaps.mean() * 100:.0f}% filled from neighbours", flush=True)


def sample(grid, x, y):
    """Bilinear lookup in a height grid at local metres."""
    x, y = np.atleast_1d(np.asarray(x, dtype=float)), np.atleast_1d(np.asarray(y, dtype=float))
    return ndimage.map_coordinates(grid, [(y - gy0) / CELL, (x - gx0) / CELL], order=1, mode="nearest")

road_shapes, map_lines, road_lines, structures = [], [], [], []
for e in OSM:
    t = e.get("tags", {})
    if e["type"] == "way" and t.get("highway") in ROAD_WIDTH and len(e.get("geometry", [])) >= 2:
        centre = LineString(line_of(e["geometry"]))
        if centre.distance(route) > MAP_WIDTH:
            continue
        tunnel, bridge = t.get("tunnel", "no") != "no", t.get("bridge", "no") != "no"
        if tunnel or bridge:
            structures.append((centre, "tunnel" if tunnel else "bridge"))
        if tunnel:  # Tunnels away from the route would be roads on top of the hill.
            continue
        road_shapes.append(centre.buffer(ROAD_WIDTH[t["highway"]] / 2, cap_style="round"))
        if not bridge:  # Bridges must not pull the road height grid towards the water below.
            road_lines.append((centre, ROAD_WIDTH[t["highway"]]))
        if t["highway"] != "service":
            map_lines.append([[round(x, 1), round(-y, 1)] for x, y in centre.simplify(4).coords])
road_tree = shapely.STRtree(road_shapes)
roads = unary_union(road_shapes).intersection(map_area)
print(f"{len(road_shapes)} road ways", flush=True)

# Roads ride a heavily smoothed terrain, and the terrain eases into them.
mask = Image.new("1", (columns, rows))
draw = ImageDraw.Draw(mask)
for line, width in road_lines:
    draw.line([((x - gx0) / CELL, (y - gy0) / CELL) for x, y in line.coords], fill=1, width=max(1, int(width / CELL)))
road_distance = ndimage.distance_transform_edt(~np.array(mask)) * CELL
road_height = ndimage.gaussian_filter(dtm, 12 / CELL)
blend = np.clip(1 - road_distance / ROAD_BLEND, 0, 1)
blend = blend * blend * (3 - 2 * blend)
terrain = ndimage.gaussian_filter(dtm, 6 / CELL) * (1 - blend) + road_height * blend

# Route height, with bridges and tunnels running straight between their ends.
along = np.arange(0, route.length, PATH_STEP)
along = np.append(along, route.length)
points = [route.interpolate(a) for a in along]
px, py = np.array([p.x for p in points]), np.array([p.y for p in points])
heights = sample(road_height, px, py)
tree = shapely.STRtree([w[0] for w in structures])
kinds = []
for p in points:
    i = tree.nearest(p)
    kinds.append(structures[i][1] if structures[i][0].distance(p) < 12 else "")
runs, start = [], None
for i, k in enumerate(kinds + [""]):
    if start is not None and k != kinds[start]:
        length = along[min(i, len(along) - 1)] - along[start]
        if kinds[start] == "bridge" or length >= MIN_TUNNEL:
            runs.append([along[start], along[min(i, len(along) - 1)], kinds[start]])
        start = None
    if start is None and k:
        start = i
spans = []
for a, b, kind in runs:
    if spans and kind == spans[-1][2] and a - spans[-1][1] < SPAN_MERGE:
        spans[-1][1] = b
    else:
        spans.append([a, b, kind])
for i, span in enumerate(spans):
    # A margin may not reach past the middle of the gap to the next span, or a bridge could swallow a portal.
    before = (span[0] - spans[i - 1][1]) / 2 if i else SPAN_MARGIN
    after = (spans[i + 1][0] - span[1]) / 2 if i + 1 < len(spans) else SPAN_MARGIN
    a, b = max(span[0] - min(SPAN_MARGIN, before), 0), min(span[1] + min(SPAN_MARGIN, after), route.length)
    span[0], span[1] = a, b
    inside = (along >= a) & (along <= b)
    heights[inside] = np.interp(along[inside], [a, b], [float(np.interp(a, along, heights)), float(np.interp(b, along, heights))])
    print(f"{span[2]:6s} {a:6.0f}-{b:6.0f} m, height {heights[inside][0]:.1f} to {heights[inside][-1]:.1f}", flush=True)
grade = np.abs(np.diff(heights)) / np.maximum(np.diff(along), 0.1) * 100
print(f"route height {heights.min():.1f}-{heights.max():.1f} m, grade p50 {np.percentile(grade, 50):.1f}% p99 {np.percentile(grade, 99):.1f}% max {grade.max():.1f}%", flush=True)
route_y = lambda a: float(np.interp(a, along, heights))

span_zone = unary_union([shapely.ops.substring(route, s[0], s[1]).buffer((TUNNEL_WIDTH if s[2] == "tunnel" else DECK_WIDTH) * 0.75, cap_style="flat") for s in spans])

# Terrain, cut into chunks. Near roads it sits under the road surface so it cannot poke through.
shapely.prepare(land)
shapely.prepare(map_area)
tx, ty = np.meshgrid(np.arange(gx0, gx1 + GRID, GRID), np.arange(gy0, gy1 + GRID, GRID))
vertex_y = sample(terrain, tx.ravel(), ty.ravel()).reshape(tx.shape)
shapely.prepare(water)
in_water = shapely.contains_xy(water, tx.ravel(), ty.ravel()).reshape(tx.shape)
# The laser knows the ground better than the coastline split does: anything well above the sea is land.
on_land = (shapely.contains_xy(land, tx.ravel(), ty.ravel()).reshape(tx.shape) | (vertex_y > 1.2)) & ~in_water
near_road = sample(road_distance, tx.ravel(), ty.ravel()).reshape(tx.shape) < GRID * 0.75
vertex_y = np.where(near_road, sample(road_height, tx.ravel(), ty.ravel()).reshape(tx.shape) - 0.5, vertex_y)
sea = ~on_land & (vertex_y < 1.0)
vertex_y = np.where(sea, -1.5, np.maximum(vertex_y, np.where(on_land, 0.3, -1.5)))
vertex_c = np.where(on_land[..., None], np.array(SNOW), np.array(WATER))
# Spans ignore the terrain, so clear a cutting wherever the ground rises above the road. Tunnels keep their hill.
reach = int(CUT_WIDTH / GRID) + 1
for a, b, kind in spans:
    ranges = [(a, a + PORTAL_CUT), (b - PORTAL_CUT, b)] if kind == "tunnel" else [(a, b)]
    for lo, hi in ranges:
        for v in np.arange(lo, hi + 1, 4.0):
            p = route.interpolate(v)
            col, row = int((p.x - gx0) / GRID), int((p.y - gy0) / GRID)
            r0, r1, c0, c1 = max(row - reach, 0), row + reach + 2, max(col - reach, 0), col + reach + 2
            near = np.hypot(tx[r0:r1, c0:c1] - p.x, ty[r0:r1, c0:c1] - p.y) < CUT_WIDTH
            vertex_y[r0:r1, c0:c1] = np.where(near, np.minimum(vertex_y[r0:r1, c0:c1], route_y(v) - 0.5), vertex_y[r0:r1, c0:c1])
centres = shapely.contains_xy(map_area, (tx[:-1, :-1] + GRID / 2).ravel(), (ty[:-1, :-1] + GRID / 2).ravel()).reshape(tx[:-1, :-1].shape)
ground_meshes = chunks()
r_, c_ = np.nonzero(centres)
cells = collections.defaultdict(list)
for key, r0, c0 in zip(zip((tx[r_, c_] // CHUNK).astype(int).tolist(), (ty[r_, c_] // CHUNK).astype(int).tolist()), r_.tolist(), c_.tolist()):
    cells[key].append((r0, c0))
for key, members in cells.items():
    r0, c0 = np.array(members).T
    corner = lambda dr, dc: np.stack([tx[r0 + dr, c0 + dc], vertex_y[r0 + dr, c0 + dc], -ty[r0 + dr, c0 + dc]], axis=1)
    colour = lambda dr, dc: vertex_c[r0 + dr, c0 + dc]
    a, b, c, d = corner(0, 0), corner(0, 1), corner(1, 1), corner(1, 0)
    ca, cb, cc, cd = colour(0, 0), colour(0, 1), colour(1, 1), colour(1, 0)
    ground_meshes[key].bulk(np.concatenate([np.stack([a, b, c], 1), np.stack([a, c, d], 1)]),
                            np.concatenate([np.stack([ca, cb, cc], 1), np.stack([ca, cc, cd], 1)]))
print(f"terrain {sum(m.triangles() for m in ground_meshes.values())} triangles", flush=True)

water_plane = Mesh()
water_plane.flat(area, 0.0, WATER)

# Road surface, subdivided so it follows the smoothed terrain. Spans get their own deck.
road_meshes = chunks()
visible_roads = roads.difference(span_zone)
x0, y0, x1, y1 = map_area.bounds
for i in range(int(x0 // CHUNK), int(x1 // CHUNK) + 1):
    for j in range(int(y0 // CHUNK), int(y1 // CHUNK) + 1):
        piece = visible_roads.intersection(box(i * CHUNK, j * CHUNK, (i + 1) * CHUNK, (j + 1) * CHUNK))
        for p in parts(piece):
            flat = shapely.get_coordinates(shapely.constrained_delaunay_triangles(p)).reshape(-1, 4, 2)[:, :3]
            t = subdivide(flat, ROAD_EDGE)
            y = sample(road_height, t[..., 0].ravel(), t[..., 1].ravel()).reshape(t.shape[:2]) + 0.06
            road_meshes[(i, j)].bulk(np.stack([t[..., 0], y, -t[..., 1]], axis=2), np.broadcast_to(np.array(ROAD), (*t.shape[:2], 3)))
print(f"roads {sum(m.triangles() for m in road_meshes.values())} triangles", flush=True)

# Decks, rails, tunnel tubes and pillars.
deck, span_walls = Mesh(), Mesh()
CONCRETE, TUBE, LIGHT = (0.55, 0.57, 0.60), (0.34, 0.35, 0.38), (1.0, 0.86, 0.6)
for a, b, kind in spans:
    offsets = np.append(np.arange(a, b, PATH_STEP / 2), b)
    centre = [route.interpolate(v) for v in offsets]
    cx, cy = np.array([p.x for p in centre]), np.array([p.y for p in centre])
    dx, dy = np.gradient(cx), np.gradient(cy)
    n = np.hypot(dx, dy)
    nx, ny = -dy / n, dx / n  # Left of travel.
    w = (TUNNEL_WIDTH if kind == "tunnel" else DECK_WIDTH) / 2
    for i, v in enumerate(offsets[:-1]):
        y0_, y1_ = route_y(v) + 0.06, route_y(offsets[i + 1]) + 0.06
        L0, R0 = (cx[i] + nx[i] * w, cy[i] + ny[i] * w), (cx[i] - nx[i] * w, cy[i] - ny[i] * w)
        L1, R1 = (cx[i + 1] + nx[i + 1] * w, cy[i + 1] + ny[i + 1] * w), (cx[i + 1] - nx[i + 1] * w, cy[i + 1] - ny[i + 1] * w)
        wx = lambda p, y: (p[0], y, -p[1])
        deck.tri(wx(L0, y0_), wx(R0, y0_), wx(R1, y1_), ROAD, (0, 1, 0))
        deck.tri(wx(L0, y0_), wx(R1, y1_), wx(L1, y1_), ROAD, (0, 1, 0))
        inward_l, inward_r = (-nx[i], 0, ny[i]), (nx[i], 0, -ny[i])  # World z is -y.
        if kind == "tunnel":
            top = TUNNEL_HEIGHT
            span_walls.wall(L0, L1, y0_ - 1, y1_ - 1, y0_ + top, y1_ + top, TUBE, inward_l)
            span_walls.wall(R0, R1, y0_ - 1, y1_ - 1, y0_ + top, y1_ + top, TUBE, inward_r)
            span_walls.tri(wx(L0, y0_ + top), wx(R0, y0_ + top), wx(R1, y1_ + top), TUBE, (0, -1, 0))
            span_walls.tri(wx(L0, y0_ + top), wx(R1, y1_ + top), wx(L1, y1_ + top), TUBE, (0, -1, 0))
            if i % 6 < 3:  # Strip lights along the roof.
                s0, s1 = (cx[i], cy[i]), (cx[i + 1], cy[i + 1])
                e0, e1 = (cx[i] + nx[i] * .5, cy[i] + ny[i] * .5), (cx[i + 1] + nx[i + 1] * .5, cy[i + 1] + ny[i + 1] * .5)
                span_walls.tri(wx(s0, y0_ + top - .05), wx(e0, y0_ + top - .05), wx(e1, y1_ + top - .05), LIGHT, (0, -1, 0))
                span_walls.tri(wx(s0, y0_ + top - .05), wx(e1, y1_ + top - .05), wx(s1, y1_ + top - .05), LIGHT, (0, -1, 0))
        else:
            for p0, p1, out in ((L0, L1, (nx[i], 0, -ny[i])), (R0, R1, (-nx[i], 0, ny[i]))):
                span_walls.wall(p0, p1, y0_ - 1.4, y1_ - 1.4, y0_ + 1.1, y1_ + 1.1, CONCRETE, out)
                span_walls.wall(p0, p1, y0_ - 1.4, y1_ - 1.4, y0_ + 1.1, y1_ + 1.1, CONCRETE, tuple(-v2 for v2 in out))
            ground_y = float(sample(terrain, cx[i], cy[i])[0])
            if i % 12 == 6 and y0_ - max(ground_y, 0) > 3:
                pillar = box(cx[i] - 1, cy[i] - 2.5, cx[i] + 1, cy[i] + 2.5)
                span_walls.extrude(pillar, lambda x, y: min(ground_y, 0) - 1, lambda x, y: y0_ - 1.2, CONCRETE)
print(f"{len(spans)} spans, {deck.triangles()} deck and {span_walls.triangles()} structure triangles", flush=True)

building_meshes, count, dropped = chunks(), 0, 0
roof_types, house_roofs, building_heights, footprints = collections.Counter(), collections.Counter(), [], []
HOUSES = {"house", "detached", "semidetached_house", "terrace", "cabin", "farm", "residential"}
for e in OSM:
    if "building" not in e.get("tags", {}):
        continue
    t = e["tags"]
    for poly in (q for g in polygons_of(e) for q in parts(g)):
        if poly.area < 15 or not building_area.contains(poly.representative_point()):
            continue
        hits = road_tree.query(poly, predicate="intersects")
        # Buildings that overlap a road in OSM (arcades, covered gates) would block the bus.
        if sum(poly.intersection(road_shapes[h]).area for h in hits) > poly.area * 0.5 or poly.distance(route) < ROUTE_CLEARANCE:
            dropped += 1
            continue
        seed = int(hashlib.md5(str(e["id"]).encode()).hexdigest(), 16)
        roof = fit_roof(poly)
        if roof is None:
            try:
                levels = float(t.get("building:levels", ""))
            except ValueError:
                levels = 2 + seed % 3  # ponytail: guessed height for buildings the laser does not show
            roof = {"eave": max(3.5, levels * 3.2 + 1.5), "ridge": 0.0}
            roof_types["guessed"] += 1
        c = poly.representative_point()
        outline = np.array(poly.exterior.coords)
        base = float(sample(terrain, outline[:, 0], outline[:, 1]).min()) - 1.0
        lift = float(sample(terrain, c.x, c.y)[0])
        kind = building_meshes[cell_of(c.x, c.y)].building(poly, roof, WALLS[seed % len(WALLS)], base, lift)
        roof_types[kind] += 1
        house_roofs[(t["building"] in HOUSES, kind)] += 1
        building_heights.append(max(roof["eave"], roof["ridge"]))
        footprints.append(poly)
        count += 1
print(f"{count} buildings, {dropped} dropped, roofs {dict(roof_types)}", flush=True)
print("houses gabled/flat:", house_roofs[(True, "gabled")], house_roofs[(True, "flat")],
      "| other gabled/flat:", house_roofs[(False, "gabled")], house_roofs[(False, "flat")], flush=True)
print("height percentiles 10/50/90/99/max:", [round(float(v), 1) for v in np.percentile(building_heights, [10, 50, 90, 99, 100])], flush=True)


def find_trees():
    """Tall laser returns that are not buildings or roads are trees. A fixed lattice keeps the result repeatable."""
    a, b, c, d = route.bounds
    gx, gy = np.meshgrid(np.arange(a - TREE_WIDTH, c + TREE_WIDTH, TREE_SPACING), np.arange(b - TREE_WIDTH, d + TREE_WIDTH, TREE_SPACING))
    gx, gy = gx.ravel(), gy.ravel()
    gx = gx + ((np.arange(len(gx)) * 2654435761) % 1000 / 1000 - 0.5) * TREE_SPACING * 0.8
    gy = gy + ((np.arange(len(gy)) * 40503) % 1000 / 1000 - 0.5) * TREE_SPACING * 0.8
    band = route.buffer(TREE_WIDTH)
    shapely.prepare(band)
    keep = shapely.contains_xy(band, gx, gy)
    gx, gy = gx[keep], gy[keep]
    h = laser.height(gx, gy)
    keep = np.isfinite(h) & (h > 3.5) & (h < 35.0) & (sample(terrain, gx, gy) > 0.6) & ~shapely.contains_xy(water, gx, gy)
    gx, gy, h = gx[keep], gy[keep], h[keep]
    blocked = unary_union([roads.buffer(1.5)] + [f.buffer(1.0) for f in footprints])
    shapely.prepare(blocked)
    keep = ~shapely.contains_xy(blocked, gx, gy)
    gx, gy, h = gx[keep], gy[keep], h[keep]
    base = sample(terrain, gx, gy)
    return [[round(float(x), 1), round(float(-y), 1), round(float(v), 1), round(float(b), 1)] for x, y, v, b in zip(gx, gy, h, base)]


trees = find_trees()
print(len(trees), "trees", flush=True)

# The bus may go on land or road close to the route. Walls keep it out of the water and on the map.
barrier = Mesh()
for p in parts(unary_union([land, roads]).intersection(play_area)):
    p = p.buffer(0).segmentize(20)
    barrier.extrude(p, lambda x, y: float(sample(terrain, x, y)[0]) - 6, lambda x, y: float(sample(terrain, x, y)[0]) + 8, ROAD)

# A closed solid has positive signed volume when every face points outward. Base 0 closes the missing floor.
check = Mesh()
check.building(box(0, 0, 10, 10), {"eave": 5.0, "ridge": 5.0}, WALLS[0], 0, 0)
tris = check.trimesh().triangles
assert np.einsum("ij,ij->i", tris[:, 0], np.cross(tris[:, 1], tris[:, 2])).sum() > 0, "building walls face inward"

scene = trimesh.Scene()
scene.add_geometry(water_plane.trimesh(), node_name="water", geom_name="water")
scene.add_geometry(barrier.trimesh(), node_name="barrier-colonly", geom_name="barrier")
scene.add_geometry(deck.trimesh(), node_name="span_deck-col", geom_name="span_deck")
scene.add_geometry(span_walls.trimesh(), node_name="span_walls-col", geom_name="span_walls")
for prefix, meshes, suffix in (("ground", ground_meshes, "-col"), ("roads", road_meshes, "-col"), ("buildings", building_meshes, "-col")):
    for (i, j), m in meshes.items():
        name = f"{prefix}_{i}_{j}".replace("-", "m")
        scene.add_geometry(m.trimesh(), node_name=name + suffix, geom_name=name)
scene.export("game/assets/city.glb")


def turn(s, w=30):
    pts = [route.interpolate(v) for v in (s - w, s, s + w)]
    h1 = math.atan2(pts[1].y - pts[0].y, pts[1].x - pts[0].x)
    h2 = math.atan2(pts[2].y - pts[1].y, pts[2].x - pts[1].x)
    return math.degrees((h2 - h1 + math.pi) % (2 * math.pi) - math.pi)


stops = ROUTE["stops"]
course, item_at, n = [], 120.0, 0
while item_at < route.length - 120:
    if all(abs(item_at - s["along_m"]) > STOP_GAP for s in stops):
        kind = PATTERN[n % len(PATTERN)]
        side = (3.0, -3.0)[n % 2]
        if kind == "ramp" and abs(turn(item_at)) > 6:  # A ramp on a bend throws the bus into the buildings.
            kind = "double" if n % 4 == 0 else "clock"
        if kind == "car" and abs(turn(item_at)) > 6:  # On the inside of a bend a parked car blocks the racing line.
            kind = "coffee" if n % 3 == 0 else "snow"
        if kind in ("car", "cones", "snow", "ramp") and any(a - 30 <= item_at <= b + 30 for a, b, _ in spans):
            kind = "clock" if n % 2 else "coffee"  # Bridges and tunnels are too narrow for blockers.
        if kind == "cones":
            course += [[item_at + k * 5, 2.5 * (1 - k), "cone"] for k in range(3)]
        else:
            course.append([item_at, side if kind == "car" else 0.0, kind])
        n += 1
    item_at += ITEM_SPACING

json.dump({"credits": "© OpenStreetMap contributors (ODbL). Rutedata: Entur (NLOD). Høydedata: Kartverket (CC BY 4.0).",
           "length_m": round(route.length, 1), "course": course,
           "stops": [{"name": s["name"], "along_m": s["along_m"], "x": s["x"], "y": round(route_y(s["along_m"]), 2), "z": -s["y"]} for s in stops],
           "path": [[round(float(x), 1), round(float(-y), 1)] for x, y in zip(px, py)],
           "heights": [round(float(h), 2) for h in heights],
           "tunnels": [[s[0], s[1]] for s in spans if s[2] == "tunnel"], "map_lines": map_lines, "trees": trees},
          open("game/data/route.json", "w"), ensure_ascii=False, separators=(",", ":"))
total = sum(m.triangles() for m in [*ground_meshes.values(), *road_meshes.values(), *building_meshes.values(), deck, span_walls])
print(f"{count} buildings, {total} triangles, {len(road_meshes)} road and {len(building_meshes)} building chunks")
print(f"route {route.length:.0f} m, {len(stops)} stops, {len(course)} items, {len(map_lines)} map lines")
