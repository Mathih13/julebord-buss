"""Vertical profiles in the game's east/north coordinates, heights in NN2000 metres."""

import gzip
import json
import math
import numpy as np
import pyproj
import shapely
from shapely.geometry import LineString, Point
from scipy.spatial import cKDTree
from scipy import sparse

FOOT = {"track", "footway", "cycleway", "path", "steps"}
MOTOR = {"Enkel bilveg", "Kanalisert veg", "Rundkjøring", "Rampe", "Gågate", "Gatetun"}


def directions(xy):
    d = np.gradient(xy, axis=0)
    return d / np.maximum(1e-6, np.linalg.norm(d, axis=1))[:, None]


class Survey:
    """Match by position AND heading. At crossing roads, the closest point alone is ambiguous."""

    def __init__(self, origin):
        with gzip.open("data/nvdb.json.gz") as f:
            records = json.load(f)
        lines = shapely.from_wkt([r[4] for r in records])
        # GEOS segmentize may leave interpolated Z undefined. Interpolate on the original segments instead.
        coords, ix = shapely.get_coordinates(lines, include_z=True, return_index=True)
        a, b = coords[:-1], coords[1:]
        valid = (ix[:-1] == ix[1:]) & np.isfinite(a[:, 2] + b[:, 2])
        ll = pyproj.Transformer.from_crs(25833, 4326, always_xy=True)
        lon, lat = ll.transform(*coords[:, :2].T)
        k = math.pi / 180 * 6371000
        coords[:, 0] = (lon - origin["lon"]) * k * math.cos(math.radians(origin["lat"]))
        coords[:, 1] = (lat - origin["lat"]) * k
        length = np.linalg.norm((b - a)[:, :2], axis=1)
        # Missing vertical fixes use -999999, not NaN. The corridor sits
        # between the submarine approaches and the hills above Kristiansand.
        valid &= (length > 0.05) & (a[:, 2] > -100) & (b[:, 2] > -100)
        n = np.ceil(length[valid] / 2).astype(int)
        seg = np.repeat(np.where(valid)[0], n)
        fraction = (np.arange(len(seg)) + 0.5 - np.repeat(n.cumsum() - n, n)) / np.repeat(n, n)
        self.xyz = a[seg] + fraction[:, None] * (b[seg] - a[seg])
        self.d = (b[seg] - a[seg])[:, :2] / length[seg, None]
        self.ids = ix[seg]
        self.records = records
        self.trees = {}
        motor = np.array([r[1] in MOTOR for r in records])[self.ids]
        for foot in (True, False):
            idx = np.where(motor != foot)[0]
            self.trees[foot] = cKDTree(self.xyz[idx, :2]), idx

    def match(self, xy, d, foot=False):
        tree, ids = self.trees[foot]
        dist, ix = tree.query(xy, k=20)
        seg = ids[ix]
        cos = np.abs((self.d[seg] * d[:, None, :]).sum(axis=2))
        cost = dist + 22 * (1 - cos)
        row = np.arange(len(dist)), cost.argmin(axis=1)
        best = seg[row]
        return self.xyz[best, 2], cost[row], self.ids[best]


def width(tags, fallback):
    if tags["highway"] in FOOT:
        return 3.4 if tags["highway"] == "cycleway" else 2.6
    try:
        return np.clip(float(tags["width"].rstrip("m ").replace(",", ".")), 3, 24)
    except (KeyError, ValueError):
        pass
    try:
        lanes = int(tags["lanes"])
        return min(24, lanes * 3.4 + (2.1 if tags.get("oneway") == "yes" else 1.6))
    except (KeyError, ValueError):
        return min(fallback, 7) if tags.get("oneway") == "yes" else fallback


class Way:
    def __init__(self, line, tags, osm, widths):
        self.line, self.tags, self.osm = line, tags, osm
        self.foot = tags["highway"] in FOOT
        self.width = width(tags, widths.get(tags["highway"]))
        self.layer = int(tags.get("layer", 0))
        # Elevated parking ramp and the path on top of Haumyrhei's portal
        # carry layer but no bridge tag. Keep their surfaces independent.
        self.kind = (
            "bridge"
            if osm in (321213673, 80424180) or tags.get("bridge", "no") != "no"
            else "tunnel"
            if tags.get("tunnel", "no") != "no"
            else "ground"
        )
        self.xy = shapely.get_coordinates(line.segmentize(5))
        self.s = np.r_[0, np.linalg.norm(np.diff(self.xy, axis=0), axis=1).cumsum()]
        self.name = tags.get("name", tags.get("ref", tags["highway"]))

    def at(self, p):
        return np.interp(self.line.project(p), self.s, self.h)


def ways_in(osm, line_of, route, widths, limit):
    ways = []
    for e in osm:
        t = e.get("tags", {})
        highway = t.get("highway")
        if highway not in widths and highway not in FOOT:
            continue
        if len(e.get("geometry", [])) < 2:
            continue
        line = shapely.remove_repeated_points(LineString(line_of(e["geometry"])))
        if line.length > 0.1 and line.distance(route) <= limit:
            ways.append(Way(line, t, e["id"], widths))
    # Keep paths that cross a road at another level and their connections.
    # Other pavement is represented by terrain, not an asphalt drive.
    path_ids = {w.osm for _, _, hi, lo in crossings(ways, route, limit) for w in (hi, lo)}
    ends = {tuple(pt) for w in ways if w.foot and w.kind != "ground" for pt in (w.xy[0], w.xy[-1])}
    return [
        w
        for w in ways
        if not w.foot or w.kind != "ground" or w.osm in path_ids or tuple(w.xy[0]) in ends or tuple(w.xy[-1]) in ends
    ]


def crossings(ways, route, limit):
    tree = shapely.STRtree([w.line for w in ways])
    result = []
    for i, w in enumerate(ways):
        for j in tree.query(w.line, predicate="intersects"):
            if j <= i:
                continue
            v = ways[j]
            for p in shapely.get_parts(w.line.intersection(v.line)):
                if p.geom_type != "Point" or p.distance(route) > limit:
                    continue
                # A common OSM node is a junction, even at a change in layer at a portal.
                if p.coords[0] in w.line.coords and p.coords[0] in v.line.coords:
                    continue
                hi, lo = sorted((w, v), key=lambda r: (r.kind == "bridge", r.kind != "tunnel", r.layer), reverse=True)
                result.append((route.project(p), p, hi, lo))
    return sorted(result, key=lambda c: c[0])


# OSM structures actually used by M1, in travel order. A proximity search also
# selected Vesterbrua, Oddernestunnelen and Ålefjærveien, all on OTHER levels.
M1 = [
    (855, 1625, "tunnel", (75359120, 75360922, 484044954, 75359092)),
    (5424, 5582, "bridge", (24440305,)),
    (7253, 7302, "bridge", (568653537,)),
    (7355, 7833, "tunnel", (568653529, 37301146)),
    (10507, 11168, "bridge", (86237972, 961132470, 533671353)),
    (11227, 11604, "tunnel", (37355499,)),
    (12393, 12429, "bridge", (172243907,)),
]


def route_profile(route, survey, laser, along):
    s = np.arange(0, route.length, 2.0)
    xy = shapely.get_coordinates(route.interpolate(s))
    z, cost, ids = survey.match(xy, directions(xy))
    dtm = laser.ground(*xy.T)
    dom = dtm + laser.height(*xy.T)
    # Discard single fixes on a crossing road. Laser ground is preferable in
    # bus bays where the NVDB reference line is on the through carriageway.
    from scipy.ndimage import median_filter, gaussian_filter1d

    z = median_filter(z, 11, mode="nearest")
    surface = np.where((cost > 4) | (np.abs(dtm - z) < 1.4), dtm, z)
    # At the rail terminal NVDB also returns the adjacent elevated carriageway.
    use = ((s >= 3700) & (s <= 3780)) | ((s >= 3345) & (s <= 3600))
    surface[use] = dtm[use]
    surface[(s >= 3320) & (s < 3345)] = np.interp(s[(s >= 3320) & (s < 3345)], [3315, 3345], [19.2, 17.9])
    for a, b, kind, _ in M1:
        mask = (s >= a - 6) & (s <= b + 6)
        surface[mask] = z[mask]
        if kind == "bridge":
            use = mask & (np.abs(dom - z) < 0.85)
            surface[use] = dom[use]
    # Entur switches carriageway at Trekanten. Spread the height change
    # between its bus bay and the portal, keeping the 150 km/h line smooth.
    clean = median_filter(surface, 9, mode="nearest")
    for _ in range(4):
        clean = gaussian_filter1d(clean, 2.6, mode="nearest")
        for i in range(1, len(clean)):
            clean[i] = min(clean[i], clean[i - 1] + 0.17)
        for i in reversed(range(len(clean) - 1)):
            clean[i] = min(clean[i], clean[i + 1] + 0.17)
    heights = np.interp(along, s, clean)
    return heights, np.interp(along, s, z)


def fit(ways, survey, laser, checks, route, along, heights):
    """Fit the entire network together. Shared OSM nodes have a single unknown.
    Robust survey residuals reject bad matches. Slope and curvature penalties
    propagate measurements along ramps and through short missing sections.
    """
    index = {}
    for w in ways:
        w.idx = np.array([index.setdefault(tuple(p), len(index)) for p in w.xy])
    xy = np.array(list(index))
    ground = laser.ground(*xy.T)
    dom = ground + laser.height(*xy.T)
    rows, data, cols, target, weights = [], [], [], [], []

    def equation(terms, height, weight):
        for i, v in terms:
            rows.append(len(target))
            cols.append(i)
            data.append(v)
        target.append(height)
        weights.append(weight)

    for w in ways:
        w.ref, cost, _ = survey.match(w.xy, directions(w.xy), w.foot)
        w.cost = cost
        sample = w.ref.copy()
        g, top = ground[w.idx], dom[w.idx]
        valid = np.isfinite(g)
        weight = np.where(cost < 4, 1.0, 0.12)
        if w.kind == "ground":
            use = valid & ((cost > 3.5) | (np.abs(g - sample) < 2) | (w.tags["highway"] == "service"))
            sample[use], weight[use] = g[use], 1.0
        if w.kind == "bridge":
            use = np.isfinite(top) & ((np.abs(top - sample) < 1.5) | (cost > 5) | (w.osm == 37056909))
            sample[use], weight[use] = top[use], 1.0
        if w.kind == "tunnel":
            weight[cost > 5] = 0.015
        for i, z, wt in zip(w.idx, sample, weight):
            equation([(i, 1.0)], z, wt)

    measured = len(target)
    slopes = []
    for w in ways:
        step = np.maximum(0.1, np.diff(w.s))
        for j, (a, b) in enumerate(zip(w.idx, w.idx[1:])):
            slopes.append(len(target))
            equation([(a, -1 / step[j]), (b, 1 / step[j])], 0, 0.6)
            if j:
                equation(
                    [(w.idx[j - 1], 1 / step[j - 1]), (a, -1 / step[j - 1] - 1 / step[j]), (b, 1 / step[j])], 0, 180
                )
        for a, b, _, ids in M1:
            if w.osm in ids or (w.osm == 217593975 and a == 855):
                for i in w.idx:
                    equation([(i, 1.0)], np.interp(route.project(Point(xy[i])), along, heights), 50)
    constraints = []
    for s, p, hi, lo in checks:
        if lo.kind == hi.kind == "ground" or lo.tags.get("area") == "yes":
            continue
        terms = []
        for w, sign in ((hi, 1), (lo, -1)):
            at = w.line.project(p)
            i = min(len(w.s) - 2, max(0, np.searchsorted(w.s, at) - 1))
            t = (at - w.s[i]) / (w.s[i + 1] - w.s[i])
            terms.extend([(w.idx[i], sign * (1 - t)), (w.idx[i + 1], sign * t)])
        constraints.append(len(target))
        equation(terms, 3.4 if lo.foot or lo.tags["highway"] == "pedestrian" else 5.65, 0)
    matrix = sparse.csr_matrix((data, (rows, cols)), shape=(len(target), len(xy)))
    weights, target = np.asarray(weights), np.asarray(target)
    # Reweighted least squares, with one-sided penalties on clearance and grade.
    active = weights.copy()
    rhs = target.copy()
    for iteration in range(8):
        weighted = matrix.T @ sparse.diags(active)
        solution = sparse.linalg.spsolve(weighted @ matrix, weighted @ rhs)
        predicted = matrix @ solution
        error = abs(predicted[:measured] - target[:measured])
        active[:measured] = weights[:measured] / np.maximum(1, error / 0.5)
        active[constraints] = np.where(predicted[constraints] < target[constraints], 400, 0)
        grade = predicted[slopes]
        active[slopes] = np.where(abs(grade) > 0.12, 120, 0.6)
        rhs[slopes] = np.where(abs(grade) > 0.12, 0.12 * np.sign(grade), 0.0)
    for w in ways:
        w.h = solution[w.idx]


class Surface:
    """Only roads running on the ground may shape the terrain."""

    def __init__(self, ways, route, along, heights, checks):
        xy, z, radius = [], [], []
        for w in ways:
            if w.kind == "ground":
                xy.extend(w.xy)
                z.extend(w.h)
                radius.extend([w.width / 2] * len(w.h))
        # Protect the centre of a crossing from a neighbouring ramp or steep verge.
        anchors = [
            (p.x, p.y, w.at(p))
            for _, p, hi, lo in checks
            for w in (hi, lo)
            if w.kind == "ground" and (hi.kind != lo.kind)
        ]
        self.fixes = np.asarray(anchors)
        self.cross = cKDTree(self.fixes[:, :2])
        self.tree = cKDTree(xy)
        self.z, self.radius = np.asarray(z), np.asarray(radius)
        s = np.arange(0, route.length, 1.0)
        self.xy = shapely.get_coordinates(route.interpolate(s))
        self.d = directions(self.xy)
        self.route = cKDTree(self.xy)
        self.along, self.heights = along, heights

    def project(self, pts):
        dist, i = self.route.query(pts)
        s = i + ((pts - self.xy[i]) * self.d[i]).sum(axis=1)
        return dist, s, np.interp(s, self.along, self.heights)

    def sample(self, pts):
        d, idx = self.tree.query(pts, k=7)
        weight = 1 / (d**2 + 1.8) ** 1.6
        z = (self.z[idx] * weight).sum(axis=1) / weight.sum(axis=1)
        edge = (d - self.radius[idx]).min(axis=1)
        dc, ic = self.cross.query(pts)
        z += np.clip(1 - dc / 7.0, 0.0, 1.0) ** 2 * (self.fixes[ic, 2] - z)
        dist, s, h = self.project(pts)
        for a, b, kind, ids in M1:
            margin = 7 if kind == "tunnel" else 1
            dist = np.where((s > a + margin) & (s < b - margin), 1000, dist)
        blend = np.clip((dist - 7.0) / 5.0, 0, 1)
        return h + (z - h) * blend, np.minimum(edge, dist - 6.0)
