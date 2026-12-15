#!/usr/bin/env -S uv run --script
# /// script
# dependencies = ["shapely>=2.1", "trimesh", "numpy", "pyproj", "scipy", "pillow"]
# ///
"""OSM + Kartverket laser heights + M1 route -> game/assets/city.glb and game/data/route.json.

Run from the repo root: tools/build_city.py
glTF axes: x = east, y = up, z = south. Node suffixes -col / -colonly make Godot build collision.
Heights are in metres above sea level. Run tools/fetch_nvdb.py before building.
"""

import collections, hashlib, json, math
import numpy as np, shapely, trimesh
from scipy import ndimage
from scipy.spatial import Delaunay
from city_data import ROUTE, OSM, MAP_WIDTH, ROAD_WIDTH, route, line_of, Laser
import road_levels as levels
import landmarks
import facades
from shapely.geometry import LineString, Polygon, Point, box
from shapely.ops import polygonize, split, unary_union

PLAY_WIDTH = 350  # Metres either side of the route the bus may reach.
BUILDING_WIDTH = 450  # Metres either side of the route that get buildings.
CHUNK = 1000  # Metres per chunk, so Godot can skip what the camera cannot see.
ROUTE_CLEARANCE = 3.0  # Buildings closer than this to the route are dropped.
ITEM_SPACING = 170  # Metres between course items.
STOP_GAP = 45  # Metres an item keeps from a stop.
WALLS = [
    (0.93, 0.91, 0.86),
    (0.90, 0.87, 0.80),
    (0.72, 0.36, 0.28),
    (0.80, 0.68, 0.48),
    (0.62, 0.66, 0.70),
    (0.56, 0.27, 0.22),
    (0.95, 0.94, 0.92),
]
ROOF, SNOW, ROAD, WATER = (0.90, 0.93, 0.97), (0.86, 0.90, 0.95), (0.27, 0.29, 0.33), (0.08, 0.20, 0.30)
MIN_RISE = 1.0  # Metres. A gable lower than this is treated as a flat roof.
GABLE_GAIN = 0.8  # A gable must cut the flat roof's error to this fraction to be chosen.
MAX_GABLE_AREA = 1200  # Square metres. Larger roofs are too complex for one ridge.
TREE_WIDTH = 320  # Metres either side of the route that get trees.
TREE_SPACING = 8.0
CELL = 4  # Metres per cell of the height grids.
ROAD_EDGE = 13.0  # Longest road triangle edge, so roads follow the terrain.
PATH_STEP = 10.0  # Metres between route height samples.
DECK_WIDTH = 13.0
TUNNEL_WIDTH = 18.0
TUNNEL_HEIGHT = 7.0
PATTERN = [
    "cones",
    "coffee",
    "car",
    "ramp",
    "nisse",
    "snow",
    "clock",
    "car",
    "ramp",
    "cones",
    "double",
    "nisse",
    "snow",
    "car",
]

play_area = route.buffer(PLAY_WIDTH)
# Continue the skyline across the harbour at Odderøya and along the Otra.
building_area = route.buffer(BUILDING_WIDTH).union(box(1740, 1500, 3000, 2450)).union(box(2450, 2850, 2900, 3470))
shapely.prepare(building_area)
map_area = route.buffer(MAP_WIDTH)
area = box(*map_area.bounds).buffer(50, join_style="mitre")


def polygons_of(e):
    """Polygons of a closed way or a multipolygon relation."""
    if e["type"] == "way":
        ring = line_of(e.get("geometry", []))
        return [Polygon(ring).buffer(0)] if len(ring) >= 4 and ring[0] == ring[-1] else []
    lines = lambda role: [
        LineString(line_of(m["geometry"]))
        for m in e.get("members", [])
        if m.get("role") == role and len(m.get("geometry", [])) >= 2
    ]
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
                left.append((mx + nx * 0.4, my + ny * 0.4))
                right.append((mx - nx * 0.4, my - ny * 0.4))
    left, right = np.array(left), np.array(right)
    land = []
    for f in faces:
        votes = (
            shapely.contains_xy(f, left[:, 0], left[:, 1]).sum()
            - shapely.contains_xy(f, right[:, 0], right[:, 1]).sum()
        )
        if votes >= 0:
            land.append(f)
    return unary_union(land)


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
        self.c += [colour if len(colour) == 4 else (*colour, 1)] * 3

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
                    self.wall(
                        a,
                        b,
                        bottom(*a),
                        bottom(*b),
                        top(*a),
                        top(*b),
                        colour,
                        (sign * (b[1] - a[1]), 0, sign * (b[0] - a[0])),
                    )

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
        v = [np.array(self.v, dtype=np.float32).reshape(-1, 3)] + [
            b.reshape(-1, 3).astype(np.float32) for b in self.bulk_v
        ]
        c = [np.array(self.c, dtype=np.float32).reshape(-1, 4)] + [
            np.column_stack([b.reshape(-1, 3), np.ones(b.size // 3)]).astype(np.float32) for b in self.bulk_c
        ]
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
dtm = dtm[
    tuple(ndimage.distance_transform_edt(gaps, return_distances=False, return_indices=True))
]  # Nearest known height.
print(f"height grid {columns}x{rows}, {gaps.mean() * 100:.0f}% filled from neighbours", flush=True)


def sample(grid, x, y):
    """Bilinear lookup in a height grid at local metres."""
    x, y = np.atleast_1d(np.asarray(x, dtype=float)), np.atleast_1d(np.asarray(y, dtype=float))
    return ndimage.map_coordinates(grid, [(y - gy0) / CELL, (x - gx0) / CELL], order=1, mode="nearest")


# The Otra river polygon runs outside the OSM extract. Recover the
# connected tidal reach from zero-height DTM cells, inside this corridor.
channels, _ = ndimage.label((np.abs(dtm) < 0.05) & ~gaps)
mouth = route.interpolate(5500)
channel = channels[round((mouth.y - gy0) / CELL), round((mouth.x - gx0) / CELL)]
assert channel, "Lundsbroa must cross the tidal reach of Otra"
runs = []
for row in np.where((gys[:, 0] > 2050) & (gys[:, 0] < 4200))[0]:
    wet = (channels[row] == channel) & (gxs[row] > 2180) & (gxs[row] < 3700)
    edges = np.flatnonzero(np.diff(np.r_[False, wet, False]))
    for start, end in edges.reshape(-1, 2):
        y = gy0 + (row - 0.5) * CELL
        runs.append(box(gx0 + (start - 0.5) * CELL, y, gx0 + (end - 0.5) * CELL, y + CELL))
otra = unary_union(runs).simplify(3)
lakes = [
    (p, float(sample(dtm, *p.representative_point().coords[0])[0]))
    for p in parts(water)
    if p.area > 600 and p.intersects(map_area)
]
water = water.union(otra)
land = land.difference(otra)

ways = levels.ways_in(OSM, line_of, route, ROAD_WIDTH, MAP_WIDTH)
checks = levels.crossings(ways, route, MAP_WIDTH)
survey = levels.Survey(ROUTE["origin"])
along = np.append(np.arange(0, route.length, PATH_STEP), route.length)
px, py = shapely.get_coordinates(route.interpolate(along)).T
heights, reference = levels.route_profile(route, survey, laser, along)
route_y = lambda a: float(np.interp(a, along, heights))
spans = [(a, b, kind) for a, b, kind, ids in levels.M1]
levels.fit(ways, survey, laser, checks, route, along, heights)
surface = levels.Surface(ways, route, along, heights, checks)
print(
    f"{len(ways)} roads, {len(checks)} crossing candidates, max grade {100 * np.max(abs(np.diff(heights) / np.diff(along))):.1f}%",
    flush=True,
)
map_lines = [
    [[round(x, 1), round(-y, 1)] for x, y in w.line.simplify(4).coords]
    for w in ways
    if not w.foot and w.tags["highway"] != "service"
]
# Include an uninterrupted M1 lane on the ground, even in stops and through
# divided roundabouts. Other levels remain intact under/above these polygons.
road_shapes, ground_shapes = [], []
for w in ways:
    shape = w.line.buffer(w.width / 2, quad_segs=4, cap_style="round" if w.kind == "ground" else "flat")
    if w.kind != "tunnel":
        road_shapes.append(shape)
    if w.kind == "ground":
        ground_shapes.append(shape)
for a, b in zip([0] + [s[1] - 0.6 for s in spans], [s[0] + 0.6 for s in spans] + [route.length]):
    shape = shapely.ops.substring(route, a, b).buffer(DECK_WIDTH / 2, cap_style="flat", quad_segs=4)
    road_shapes.append(shape)
    ground_shapes.append(shape)
road_tree = shapely.STRtree(road_shapes)
roads = unary_union(road_shapes).intersection(map_area)
visible_roads = unary_union(ground_shapes).intersection(map_area)
# At both Sjølystveien and Vigvollåsen the shoulder of a third way
# extends over the lower path. Trim the overhang back to its abutment.
for _, p, hi, lo in checks:
    if hi.osm in (173822284, 1133780035) and lo.osm in (829752126, 787191793):
        visible_roads = visible_roads.difference(lo.line.buffer(lo.width / 2 + 0.1).intersection(p.buffer(5)))
shapely.prepare(map_area)
shapely.prepare(water)
shapely.prepare(land)
terrain = ndimage.gaussian_filter(dtm, 0.55)
# Shape embankments and cuttings using the fitted road shoulder instead of
# blurring the hill into its carriageway. Keep the raw DTM outside the verge.
for start in range(0, rows, 64):
    sl = slice(start, start + 64)
    q = np.column_stack([gxs[sl].ravel(), gys[sl].ravel()])
    close = surface.tree.query(q, distance_upper_bound=22)[0] < 22
    z, edge = surface.sample(q[close])
    blend = np.clip((edge - 1.5) / 6, 0, 1)
    grid = terrain[sl].reshape(-1)
    grid[close] = z - 0.36 + (grid[close] - z + 0.36) * blend

# Terrain points have an identical spacing at chunk boundaries. Deduplicate
# them in the GLB, leaving walls/buildings unshared for the importer.
ground_meshes, road_meshes = chunks(), chunks()
x0, y0, x1, y1 = map_area.bounds
tubes = [w for w in ways if w.kind == "tunnel"]
portals = []
tube_nodes = collections.Counter(tuple(p) for w in tubes for p in (w.xy[0], w.xy[-1]))
for w in tubes:
    for end in (0, -1):
        if tube_nodes[tuple(w.xy[end])] == 1:
            portals.append((*w.xy[end], w.h[end], w.width / 2))
for a, b, kind in spans:
    if kind == "tunnel":
        for s in (a, b):
            portals.append((*route.interpolate(s).coords[0], route_y(s), TUNNEL_WIDTH / 2))
bores = [(w.line, (w.s, w.h), w.width / 2, 2.9 if w.foot else 4.8) for w in tubes]
for a, b, kind in spans:
    if kind == "tunnel":
        bores.append((shapely.ops.substring(route, a, b), (along - a, heights), TUNNEL_WIDTH / 2, TUNNEL_HEIGHT))
tube_tree = shapely.STRtree([b[0] for b in bores])
underpasses = np.asarray(
    [
        (p.x, p.y, lo.at(p))
        for _, p, hi, lo in checks
        if hi.kind == "bridge" and lo.kind != "tunnel" and not lo.tags.get("area")
    ]
)
under_tree = levels.cKDTree(underpasses[:, :2])
portal_tree = levels.cKDTree(np.array(portals)[:, :2])
for i in range(int(x0 // CHUNK), int(x1 // CHUNK) + 1):
    for j in range(int(y0 // CHUNK), int(y1 // CHUNK) + 1):
        tile = box(i * CHUNK, j * CHUNK, (i + 1) * CHUNK, (j + 1) * CHUNK)
        if not map_area.intersects(tile):
            continue
        tx, ty = np.meshgrid(np.arange(0, CHUNK + 1, CELL), np.arange(0, CHUNK + 1, CELL))
        pts = np.column_stack([tx.ravel(), ty.ravel()]) + [i * CHUNK, j * CHUNK]
        dr = surface.route.query(pts, distance_upper_bound=105)[0]
        dp = portal_tree.query(pts, distance_upper_bound=30)[0]
        coarse = ((pts % 20) == 0).all(axis=1)
        medium = ((pts % 12) == 0).all(axis=1) & (surface.tree.query(pts, distance_upper_bound=22)[0] < 22) | (
            ((pts % 8) == 0).all(axis=1) & (dr < 80)
        )
        # Quays and the winding Otra shore need a finer edge than the high hills.
        elevation = sample(dtm, *pts.T)
        shoreline = ((pts % 8) == 0).all(axis=1) & (elevation < 3.5) & (elevation > 0.05)
        keep = (
            shoreline
            | (under_tree.query(pts, distance_upper_bound=16)[0] < 16)
            | coarse
            | medium
            | (dr < 21)
            | (dp < 25)
            | ((pts % CHUNK) == 0).any(axis=1)
        )
        pts = pts[keep]
        x, y = pts.T
        z = sample(terrain, x, y)
        on_land = (shapely.contains_xy(land, x, y) | (z > 1.2)) & ~shapely.contains_xy(water, x, y)
        z = np.where(~on_land & (z < 1.0), -1.5, np.maximum(z, np.where(on_land, 0.3, -1.5)))
        road_z, edge = surface.sample(pts)
        z = np.where(edge < np.where(dr[keep] < 21, 3.6, 8.0), road_z - 0.4, z)
        for lake, level in lakes:
            if lake.intersects(tile):
                inside = shapely.contains_xy(lake, x, y)
                z[inside] = np.minimum(z[inside], level - 0.6)
        # Where embankments converge, the lower road must still have a
        # level cutting between the abutments. Never raise terrain to a deck.
        for k in under_tree.query_ball_point(tile.centroid.coords[0], CHUNK * 0.72 + 15):
            ux, uy, uz = underpasses[k]
            below = (x - ux) ** 2 + (y - uy) ** 2 < 8.5**2
            z[below] = np.minimum(z[below], uz - 0.65)
        # Take terrain below the opening. The tunnel roof itself covers the cut.
        for k in portal_tree.query_ball_point(tile.centroid.coords[0], CHUNK * 0.72 + 25):
            ex, ey, h, r = portals[k]
            close = (x - ex) ** 2 + (y - ey) ** 2 < (r + 5) ** 2
            z[close] = np.minimum(z[close], h - 0.8)
        tri = Delaunay(pts).simplices
        mid = pts[tri].mean(axis=1)
        tri = tri[shapely.contains_xy(map_area, *mid.T)]
        # Clip faces at each bore, retaining the hillside above the ceiling.
        mid = pts[tri].mean(axis=1)
        centres_y = z[tri]
        low, high = centres_y.min(axis=1), centres_y.max(axis=1)
        remove = np.zeros(len(tri), bool)
        for k in tube_tree.query(tile.buffer(20)):
            bore, profile, radius, top = bores[k]
            x0b, y0b, x1b, y1b = bore.bounds
            reach = radius + 5
            idx = np.where(
                (mid[:, 0] > x0b - reach)
                & (mid[:, 0] < x1b + reach)
                & (mid[:, 1] > y0b - reach)
                & (mid[:, 1] < y1b + reach)
            )[0]
            if not len(idx):
                continue
            proj = shapely.points(mid[idx])
            dist = shapely.distance(bore, proj)
            ly = np.interp(shapely.line_locate_point(bore, proj), *profile)
            remove[idx] |= (dist < radius + 3.5) & (high[idx] > ly - 0.05) & (low[idx] < ly + top)
        tri = tri[~remove]
        ground_meshes[i, j].bulk(np.stack([x, z, -y], axis=1)[tri], np.where(on_land[:, None], SNOW, WATER)[tri])
        piece = visible_roads.intersection(tile)
        for p in parts(piece):
            flat = shapely.get_coordinates(shapely.constrained_delaunay_triangles(p)).reshape(-1, 4, 2)[:, :3]
            if not len(flat):
                continue
            t = subdivide(flat, ROAD_EDGE)
            close = surface.route.query(t.mean(axis=1))[0] < 18
            if close.any():
                t = np.concatenate((t[~close], subdivide(t[close], 7.0)))
            refine = surface.cross.query(t.mean(axis=1))[0] < 11
            if refine.any():
                t = np.concatenate((t[~refine], subdivide(t[refine], 2.8)))
            # At the Kolsdalen stop the camber changes within a triangle.
            # Refine the bay without changing the route height samples.
            bay = np.linalg.norm(t.mean(axis=1) - [550, 1615], axis=1) < 12
            if bay.any():
                t = np.concatenate((t[~bay], subdivide(t[bay], 2.2)))
            y = surface.sample(t.reshape(-1, 2))[0].reshape(t.shape[:2]) + 0.06
            # At the east portal of Haumyrheitunnelen the road above and
            # the road below are 12 m apart. A triangle between them forms
            # a vertical curtain through the bore. Keep the two decks apart.
            curtain = (np.ptp(y, axis=1) > 5) & (np.linalg.norm(t.mean(axis=1) - [6543, 4064], axis=1) < 15)
            t, y = t[~curtain], y[~curtain]
            road_meshes[i, j].bulk(
                np.stack([t[..., 0], y, -t[..., 1]], axis=2), np.broadcast_to(np.array(ROAD), (*t.shape[:2], 3))
            )
print(
    f"terrain {sum(m.triangles() for m in ground_meshes.values())}, roads {sum(m.triangles() for m in road_meshes.values())}",
    flush=True,
)
water_plane = Mesh()
for lake, level in lakes:
    if level > 0.3:
        water_plane.flat(lake, level, WATER)
# Vågsbygdporten actually passes below sea level.
water_plane.flat(area.difference(unary_union([w.line.buffer(18) for w in tubes if w.h.min() < 1.0])), 0.0, WATER)

# Decks remain distinct even where two tunnels pass underneath a third road.
# Separate wall chunks avoid drawing all of the E18 when one portal is visible.
decks, walls = chunks(), chunks()
CONCRETE, TUBE, LIGHT = (0.55, 0.57, 0.60), (0.34, 0.35, 0.38), (1.0, 0.86, 0.6)
route_ids = {osm for _, _, _, ids in levels.M1 for osm in ids}
m1_tubes = [shapely.ops.substring(route, a, b).buffer(TUNNEL_WIDTH / 2 + 0.25) for a, b, k in spans if k == "tunnel"]
m1_tubes = unary_union(m1_tubes)
shapely.prepare(m1_tubes)

wx = lambda p, y: (p[0], y, -p[1])


def structure(xy, h, width, kind, osm=None, foot=False):
    # A mitred ribbon follows the centre line. Shared profile points provide
    # the same deck positions to the road surface, fascia and collision.
    tangent = levels.directions(xy)
    normal = np.column_stack([-tangent[:, 1], tangent[:, 0]])
    left, right = xy + normal * width / 2, xy - normal * width / 2
    d, s, route_z = surface.project(xy)
    h = h + 0.06
    ground = sample(terrain, *xy.T)
    lengths = np.r_[0, np.cumsum(np.linalg.norm(np.diff(xy, axis=0), axis=1))]
    for i, (a, b) in enumerate(zip(xy, xy[1:])):
        mid = (a + b) / 2
        if not shapely.contains_xy(map_area, *mid):
            continue
        cell = cell_of(*mid)
        deck, wall = decks[cell], walls[cell]
        y, z = h[i], h[i + 1]
        l, r, ll, rr = left[i], right[i], left[i + 1], right[i + 1]
        out = (normal[i, 0], 0, -normal[i, 1])
        near = osm and d[i] < width / 2 + 10 and abs(y - route_z[i]) < 4.8
        # At a bifurcation the parallel link can begin inside the M1 tube.
        if near and kind == "tunnel" and m1_tubes.contains(Point(mid)):
            continue
        deck.tri(wx(l, y), wx(r, y), wx(rr, z), ROAD, (0, 1, 0))
        deck.tri(wx(l, y), wx(rr, z), wx(ll, z), ROAD, (0, 1, 0))
        if kind == "tunnel":
            top = TUNNEL_HEIGHT if not osm else (2.9 if foot else 4.8)
            for p, q, side in ((l, ll, np.negative(out)), (r, rr, out)):
                if not near or not m1_tubes.intersects(LineString([p, q])):
                    wall.wall(p, q, y - 0.25, z - 0.25, y + top, z + top, TUBE, side)
            wall.tri(wx(l, y + top), wx(r, y + top), wx(rr, z + top), TUBE, (0, -1, 0))
            wall.tri(wx(l, y + top), wx(rr, z + top), wx(ll, z + top), TUBE, (0, -1, 0))
            if not osm and i in (0, len(xy) - 2):
                # The broad lintel and jambs close the cut in the hillside.
                first = i == 0
                v = i if first else i + 1
                t = tangent[v] * (-1 if first else 1)
                face = (t[0], 0, -t[1])
                outer = normal[v] * (width / 2 + 2)
                high = h[v] + top
                wall.wall(xy[v] - outer, xy[v] + outer, high, high, high + 1.6, high + 1.6, CONCRETE, face)
                for sign in (-1, 1):
                    inner = xy[v] + sign * normal[v] * (width / 2)
                    wall.wall(inner, xy[v] + sign * outer, h[v] - 0.5, h[v] - 0.5, high, high, CONCRETE, face)
            if not foot and i % 6 < 3:
                e, f = a + normal[i] * 0.5, b + normal[i + 1] * 0.5
                wall.tri(wx(a, y + top - 0.05), wx(e, y + top - 0.05), wx(f, z + top - 0.05), LIGHT, (0, -1, 0))
                wall.tri(wx(a, y + top - 0.05), wx(f, z + top - 0.05), wx(b, z + top - 0.05), LIGHT, (0, -1, 0))
        else:
            depth = 0.32 if foot else 0.72
            varodd = osm in (1063702338, 159211907, 533671355, 533671354) or (not osm and 10507 <= s[i] <= 11168)
            # Three sea piers and a 260 m main span. Chainages estimated
            # from the banks, with the main channel towards the Søm end.
            supports = (10604, 10740, 11000)
            if varodd:
                # Varoddbrua's variable-depth box girder deepens over the piers.
                def girder(v):
                    distance = min(abs(v - pier) for pier in supports)
                    return 2.0 + 5.8 * max(0, 1 - distance / 110) ** 2

                depth = girder(s[i])
            end_depth = girder(s[i + 1]) if varodd else depth
            for p, q, side in ((l, ll, out), (r, rr, np.negative(out))):
                if near and LineString([p, q]).distance(route) < 5.8:
                    continue
                wall.wall(p, q, y - depth, z - end_depth, y + 1.0, z + 1.0, CONCRETE, side)
                wall.wall(p, q, y - 0.08, z - 0.08, y + 1.0, z + 1.0, CONCRETE, np.negative(side))
            wall.tri(wx(l, y - depth), wx(r, y - depth), wx(rr, z - end_depth), CONCRETE, (0, -1, 0))
            wall.tri(wx(l, y - depth), wx(rr, z - end_depth), wx(ll, z - end_depth), CONCRETE, (0, -1, 0))
            spacing = 60 if not foot else 28
            support = (lengths[i] + spacing / 2) // spacing != (lengths[i + 1] + spacing / 2) // spacing
            if varodd:
                support = any(min(s[i], s[i + 1]) <= v < max(s[i], s[i + 1]) for v in supports)
            # The cycle lane and service ledge share the main box girder.
            if osm in (533671350, 1076726933, 1374271691):
                support = False
            if support and y - max(ground[i], 0) > 3.5:
                # Never plant a pier in a road or footpath underneath.
                pier = Polygon(
                    [
                        mid + normal[i] * u + tangent[i] * v * (2.3 if varodd else 0.85)
                        for u, v in [(-width * 0.23, -1), (width * 0.23, -1), (width * 0.23, 1), (-width * 0.23, 1)]
                    ]
                )
                if not visible_roads.intersects(pier.buffer(1.5)) and (varodd or not osm or pier.distance(route) > 9):
                    wall.extrude(pier, lambda x, y: min(ground[i], 0) - 1, lambda x, v: y - depth + 0.3, CONCRETE)


shapely.prepare(visible_roads)
for w in ways:
    if w.kind == "ground" or w.osm in route_ids:
        continue
    structure(w.xy, w.h, w.width, w.kind, w.osm, w.foot)
for a, b, kind in spans:
    offsets = np.linspace(a, b, math.ceil((b - a) / 5) + 1)
    structure(
        shapely.get_coordinates(route.interpolate(offsets)),
        np.interp(offsets, along, heights),
        TUNNEL_WIDTH if kind == "tunnel" else DECK_WIDTH,
        kind,
    )

landmark_meshes = {}
building_meshes, count, dropped = chunks(), 0, 0
roof_types, house_roofs, building_heights, footprints = collections.Counter(), collections.Counter(), [], []
HOUSES = {"house", "detached", "semidetached_house", "terrace", "cabin", "farm", "residential"}
scheduled = collections.Counter()
for e in OSM:
    if "building" not in e.get("tags", {}):
        continue
    t = e["tags"]
    for poly in (q for g in polygons_of(e) for q in parts(g)):
        if e["id"] in landmarks.NAMES:
            name = "landmark_" + landmarks.NAMES[e["id"]]
            mesh = landmark_meshes.setdefault(name, Mesh())
            c = poly.representative_point()
            base = float(sample(dtm, c.x, c.y)[0])
            if e["id"] == 9407884:
                base = 77.0  # Lower, street-facing entrance level.
            landmarks.build(mesh, poly, e["id"], base)
            footprints.append(poly)
            continue
        if poly.area < 15 or not building_area.contains(poly.representative_point()):
            continue
        hits = road_tree.query(poly, predicate="intersects")
        # Buildings that overlap a road in OSM (arcades, covered gates) would block the bus.
        if (
            sum(poly.intersection(road_shapes[h]).area for h in hits) > poly.area * 0.5
            or poly.distance(route) < ROUTE_CLEARANCE
        ):
            dropped += 1
            continue
        seed = int(hashlib.md5(str(e["id"]).encode()).hexdigest(), 16)
        roof = fit_roof(poly)
        if roof is not None and t.get("roof:shape") == "flat":
            roof = {"eave": (roof["eave"] + roof["ridge"]) / 2, "ridge": 0.0}
        if roof is None:
            try:
                floors = float(t.get("building:levels", ""))
            except ValueError:
                floors = 2 + seed % 3
            try:
                height = float(t.get("height", "").rstrip(" m"))
            except ValueError:
                height = max(3.5, floors * 3.2 + 1.5)
            roof = {"eave": height, "ridge": 0.0}
            roof_types["guessed"] += 1
        c = poly.representative_point()
        outline = np.array(poly.exterior.coords)
        base = float(sample(terrain, outline[:, 0], outline[:, 1]).min()) - 1.0
        lift = float(sample(terrain, c.x, c.y)[0])
        # Small timber houses in Posebyen are predominantly pale painted wood.
        palette = (
            [0, 1, 6, 0, 6, 3] if 2110 < c.x < 2790 and 2480 < c.y < 3100 and poly.area < 280 else range(len(WALLS))
        )
        colour = {"white": 6, "yellow": 3, "#573627": 5}.get(t.get("building:colour"), palette[seed % len(palette)])
        paint = WALLS[colour]
        if poly.distance(route) <= 80 or e["id"] in facades.OVERRIDES:
            roof, paint = facades.schedule(e["id"], t, poly, roof, paint, seed, route.project(c))
            scheduled["override" if e["id"] in facades.OVERRIDES else "inferred"] += 1
        kind = building_meshes[cell_of(c.x, c.y)].building(poly, roof, paint, base, lift)
        roof_types[kind] += 1
        house_roofs[(t["building"] in HOUSES, kind)] += 1
        building_heights.append(max(roof["eave"], roof["ridge"]))
        footprints.append(poly)
        count += 1
print("Facade kit", dict(scheduled), flush=True)
print(f"{count} buildings, {dropped} dropped, roofs {dict(roof_types)}", flush=True)
print(
    "houses gabled/flat:",
    house_roofs[(True, "gabled")],
    house_roofs[(True, "flat")],
    "| other gabled/flat:",
    house_roofs[(False, "gabled")],
    house_roofs[(False, "flat")],
    flush=True,
)
print(
    "height percentiles 10/50/90/99/max:",
    [round(float(v), 1) for v in np.percentile(building_heights, [10, 50, 90, 99, 100])],
    flush=True,
)


def find_trees():
    """Tall laser returns that are not buildings or roads are trees. A fixed lattice keeps the result repeatable."""
    a, b, c, d = route.bounds
    gx, gy = np.meshgrid(
        np.arange(a - TREE_WIDTH, c + TREE_WIDTH, TREE_SPACING), np.arange(b - TREE_WIDTH, d + TREE_WIDTH, TREE_SPACING)
    )
    gx, gy = gx.ravel(), gy.ravel()
    gx = gx + ((np.arange(len(gx)) * 2654435761) % 1000 / 1000 - 0.5) * TREE_SPACING * 0.8
    gy = gy + ((np.arange(len(gy)) * 40503) % 1000 / 1000 - 0.5) * TREE_SPACING * 0.8
    band = route.buffer(TREE_WIDTH)
    shapely.prepare(band)
    keep = shapely.contains_xy(band, gx, gy)
    gx, gy = gx[keep], gy[keep]
    h = laser.height(gx, gy)
    keep = (
        np.isfinite(h) & (h > 3.5) & (h < 35.0) & (sample(terrain, gx, gy) > 0.6) & ~shapely.contains_xy(water, gx, gy)
    )
    gx, gy, h = gx[keep], gy[keep], h[keep]
    blocked = unary_union([roads.buffer(1.5)] + [f.buffer(1.0) for f in footprints])
    shapely.prepare(blocked)
    keep = ~shapely.contains_xy(blocked, gx, gy)
    gx, gy, h = gx[keep], gy[keep], h[keep]
    base = sample(terrain, gx, gy)
    return [
        [round(float(x), 1), round(float(-y), 1), round(float(v), 1), round(float(b), 1)]
        for x, y, v, b in zip(gx, gy, h, base)
    ]


trees = find_trees()
print(len(trees), "trees", flush=True)

# The bus may go on land or road close to the route. Walls keep it out of the water and on the map.
barrier = Mesh()
for p in parts(unary_union([land, roads]).intersection(play_area)):
    p = p.buffer(0).segmentize(20)
    barrier.extrude(
        p, lambda x, y: float(sample(terrain, x, y)[0]) - 6, lambda x, y: float(sample(terrain, x, y)[0]) + 8, ROAD
    )

# A closed solid has positive signed volume when every face points outward. Base 0 closes the missing floor.
check = Mesh()
check.building(box(0, 0, 10, 10), {"eave": 5.0, "ridge": 5.0}, WALLS[0], 0, 0)
tris = check.trimesh().triangles
assert np.einsum("ij,ij->i", tris[:, 0], np.cross(tris[:, 1], tris[:, 2])).sum() > 0, "building walls face inward"

scene = trimesh.Scene()
scene.add_geometry(water_plane.trimesh(), node_name="water", geom_name="water")
scene.add_geometry(barrier.trimesh(), node_name="barrier-colonly", geom_name="barrier")
for prefix, meshes, suffix in (
    ("span_deck", decks, "-col"),
    ("span_walls", walls, "-col"),
    ("ground", ground_meshes, "-col"),
    ("roads", road_meshes, "-col"),
    ("buildings", building_meshes, "-col"),
):
    for (i, j), m in meshes.items():
        name = f"{prefix}_{i}_{j}".replace("-", "m")
        if not m.triangles():
            continue
        mesh = m.trimesh()
        if prefix in ("ground", "roads"):
            mesh.merge_vertices()
        scene.add_geometry(mesh, node_name=name + suffix, geom_name=name)
for name, mesh in landmark_meshes.items():
    scene.add_geometry(mesh.trimesh(), node_name=name + "-col", geom_name=name)
print("landmarks", {k: m.triangles() for k, m in landmark_meshes.items()}, flush=True)
scene.export("game/assets/city.glb")


def turn(s, w=30):
    pts = [route.interpolate(v) for v in (s - w, s, s + w)]
    h1 = math.atan2(pts[1].y - pts[0].y, pts[1].x - pts[0].x)
    h2 = math.atan2(pts[2].y - pts[1].y, pts[2].x - pts[1].x)
    return math.degrees((h2 - h1 + math.pi) % (2 * math.pi) - math.pi)


stops = ROUTE["stops"]
# Preserve the original unobstructed run under Vesterbrua and on the
# approach to Lundsbroa even though neither now needs a long deck margin.
protected = spans + [(3445, 3585, "underpass"), (5390, 5424, "approach")]
course, item_at, n = [], 120.0, 0
while item_at < route.length - 120:
    if all(abs(item_at - s["along_m"]) > STOP_GAP for s in stops):
        kind = PATTERN[n % len(PATTERN)]
        side = (3.0, -3.0)[n % 2]
        if kind == "ramp" and abs(turn(item_at)) > 6:  # A ramp on a bend throws the bus into the buildings.
            kind = "double" if n % 4 == 0 else "clock"
        if kind == "car" and abs(turn(item_at)) > 6:  # On the inside of a bend a parked car blocks the racing line.
            kind = "coffee" if n % 3 == 0 else "snow"
        if kind in ("car", "cones", "snow", "ramp") and any(a - 30 <= item_at <= b + 30 for a, b, _ in protected):
            kind = "clock" if n % 2 else "coffee"  # Bridges and tunnels are too narrow for blockers.
        if kind == "cones":
            course += [[item_at + k * 5, 2.5 * (1 - k), "cone"] for k in range(3)]
        else:
            course.append([item_at, side if kind == "car" else 0.0, kind])
        n += 1
    item_at += ITEM_SPACING

# The Entur line doubles back 8 m at the Strømsdalen bay. This makes the
# nearest curve offset skip past the stop before boarding can finish.
# Keep the full pavement and surveyed stop, easing only the two points
# of the driving line that reverse direction inside the bay.
driving_path = [[round(float(x), 1), round(float(-y), 1)] for x, y in zip(px, py)]
for stop in stops:
    if stop["stop_id"] != "NSR:Quay:41212":
        continue
    i = round(stop["along_m"] / PATH_STEP)
    points = np.asarray(driving_path[i - 1 : i + 3])
    if np.dot(points[1] - points[0], points[2] - points[1]) < 0:
        driving_path[i : i + 2] = [
            [round((a + 2 * b + c) / 4, 1) for a, b, c in zip(*driving_path[j - 1 : j + 2])]
            for j in (i, i + 1)
        ]

json.dump(
    {
        "credits": "© OpenStreetMap contributors (ODbL). Rutedata: Entur (NLOD). Vegnett: Statens vegvesen NVDB (NLOD). Høydedata: Kartverket (CC BY 4.0).",
        "length_m": round(route.length, 1),
        "course": course,
        "stops": [
            {
                "name": s["name"],
                "along_m": s["along_m"],
                "x": s["x"],
                "y": round(route_y(s["along_m"]), 2),
                "z": -s["y"],
            }
            for s in stops
        ],
        "path": driving_path,
        "heights": [round(float(h), 2) for h in heights],
        "tunnels": [[s[0], s[1]] for s in spans if s[2] == "tunnel"],
        "map_lines": map_lines,
        "trees": trees,
    },
    open("game/data/route.json", "w"),
    ensure_ascii=False,
    separators=(",", ":"),
)
total = sum(
    m.triangles()
    for m in [
        *ground_meshes.values(),
        *road_meshes.values(),
        *building_meshes.values(),
        *decks.values(),
        *walls.values(),
        *landmark_meshes.values(),
    ]
)
print(f"{count} buildings, {total} triangles, {len(road_meshes)} road and {len(building_meshes)} building chunks")
print(f"route {route.length:.0f} m, {len(stops)} stops, {len(course)} items, {len(map_lines)} map lines")
