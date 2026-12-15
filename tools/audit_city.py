#!/usr/bin/env -S uv run --script
# /// script
# dependencies = ["shapely>=2.1", "trimesh", "embreex", "numpy", "pyproj", "scipy", "pillow"]
# ///
"""Ray test the exported GLB. Run from repo root, optionally with --before old.glb --out /tmp/audit."""

import argparse
import csv
import json
from pathlib import Path

import numpy as np
import trimesh
from PIL import Image, ImageDraw
from trimesh.ray.ray_pyembree import RayMeshIntersector
from city_data import ROUTE, OSM, MAP_WIDTH, ROAD_WIDTH, route, line_of, Laser
import road_levels as levels


def scene_mesh(scene, prefixes):
    return trimesh.util.concatenate([m for name, m in scene.geometry.items() if name.startswith(prefixes)])


def rays(mesh, xz, y, dy):
    origin = np.column_stack([xz[:, 0], y, xz[:, 1]])
    hit = RayMeshIntersector(mesh, scale_to_box=False)
    dirs = np.zeros_like(origin)
    dirs[:, 1] = dy
    out = np.full(len(y), np.nan)
    _, idx, pos = hit.intersects_id(origin, dirs, return_locations=True, multiple_hits=False)
    out[idx] = pos[:, 1]
    return out


def audit_route(scene, road, data, survey, laser):
    ground = scene_mesh(scene, ("ground",))
    wall = scene_mesh(scene, ("span_walls", "barrier", "buildings", "landmark"))
    path = np.array(data["path"])
    offsets = np.arange(len(path)) * 10.0
    offsets[-1] = data["length_m"]
    s = np.arange(1, offsets[-1], 1)
    pts = np.stack([np.interp(s, offsets, x) for x in path.T], axis=1)
    h = np.interp(s, offsets, data["heights"])
    d = levels.directions(pts)
    for lateral in (0, 2.8, -2.8):
        xy = pts + np.stack([-d[:, 1], d[:, 0]], axis=1) * lateral
        z = rays(road, xy, h + 2.5, -1)
        y = rays(ground, xy, h + 6.7, -1)
        c = rays(wall, xy, h + 0.3, 1)
        for label, mask, err in [
            ("missing", ~np.isfinite(z), z),
            ("height > 35 cm", abs(z - h) > 0.35, z - h),
            ("terrain", y > h + 0.2, y - h),
            ("obstruction", c < h + 3.5, c - h),
        ]:
            idx = np.where(mask)[0]
            print(
                f"{lateral:+}m {label} {len(idx)}",
                [
                    (int(g[0] + 1), int(g[-1] + 1), round(float(max(abs(err[g]))), 2))
                    for g in np.split(idx, np.where(np.diff(idx) > 1)[0] + 1)
                    if len(g)
                ][:15],
            )
    _, ref = levels.route_profile(route, survey, laser, offsets)
    err = abs(ref - data["heights"])
    print(
        "M1 vs matched NVDB (median / p95 / maximum, metres)",
        np.percentile(err, [50, 95, 100]).round(2),
        "max at",
        offsets[err.argmax()],
    )
    for a, b, kind, _ in levels.M1:
        if kind == "bridge":
            x, z = path[(offsets >= a) & (offsets <= b)].T
            dom = laser.ground(x, -z) + laser.height(x, -z)
            diff = abs(dom - np.array(data["heights"])[(offsets >= a) & (offsets <= b)])
            print(a, "vs unfiltered DOM", np.percentile(diff, [50, 95, 100]).round(2))


def survey_way(w, p):
    return np.interp(w.line.project(p), w.s, w.ref)


def sight_lines(scene, data):
    """Find candidate viewpoints along M1, without weather, vegetation or moving objects."""
    fixed = scene_mesh(scene, ("buildings", "ground", "span_walls", "span_deck", "roads", "landmark"))
    tree = RayMeshIntersector(fixed, scale_to_box=False)
    path = np.array(data["path"])
    origin = np.column_stack([path[:, 0], np.array(data["heights"]) + 4.5, path[:, 1]])
    heading = levels.directions(path)
    for name, mesh in scene.geometry.items():
        if not name.startswith("landmark"):
            continue
        vertices = mesh.vertices[mesh.vertices[:, 1] > np.percentile(mesh.vertices[:, 1], 40)]
        targets = vertices[:: max(1, len(vertices) // 100)]
        distance = np.linalg.norm(origin - mesh.centroid, axis=1)
        near = np.where(distance < 900)[0]
        if not len(near) or not len(targets):
            continue
        eye = np.repeat(origin[near], len(targets), axis=0)
        ray = np.tile(targets, (len(near), 1)) - eye
        length = np.linalg.norm(ray, axis=1)
        bearing = (np.repeat(heading[near], len(targets), axis=0) * ray[:, [0, 2]]).sum(axis=1)
        _, idx, hit = tree.intersects_id(eye, ray, return_locations=True, multiple_hits=False)
        depth = np.full(len(length), np.inf)
        depth[idx] = np.linalg.norm(hit - eye[idx], axis=1)
        seen = (depth >= length - 0.6) & (bearing > 0.64 * length)
        count = seen.reshape(len(near), -1).sum(axis=1)
        if count.max() >= 3:
            print(
                name,
                "best M1 sample",
                10 * near[count.argmax()],
                "closest view",
                round(distance[near[count >= 3]].min()),
            )
        else:
            print(name, "no clear forward view")


def audit_crossings(scene, road, checks, out, laser):
    xz = np.array([(p.x, -p.y) for _, p, h, l in checks])
    dtm = laser.ground(xz[:, 0], -xz[:, 1])
    dom = dtm + laser.height(xz[:, 0], -xz[:, 1])
    high = np.array([h.at(p) for _, p, h, l in checks])
    low = np.array([l.at(p) for _, p, h, l in checks])
    top = rays(road, xz, high + 2.5, -1)
    base = rays(road, xz, low + 2.5, -1)
    roof = rays(scene_mesh(scene, ("span_walls", "ground", "roads", "span_deck")), xz, base + 0.2, 1)
    groups = []
    errors = []
    close = []
    clearances = {True: [], False: []}
    laser_errors = []
    with (out / "crossings.csv").open("w") as f:
        writer = csv.writer(f, lineterminator="\n")
        writer.writerow(
            "view route_m distance_m east north upper_osm lower_osm upper lower upper_type lower_type upper_mesh lower_mesh upper_nvdb lower_nvdb separation free_height dtm dom status".split()
        )
        for (s, p, h, l), t, b, c, g, v in zip(checks, top, base, roof, dtm, dom):
            group = next((i for i, q in enumerate(groups) if q.distance(p) < 64), len(groups))
            if group == len(groups):
                groups.append(p)
            ref_h, ref_l = survey_way(h, p), survey_way(l, p)
            clearance = min(t, c) - b
            if h.tags.get("area") == "yes" or l.tags.get("area") == "yes":
                status = "area edge"
            elif h.kind == l.kind == "ground":
                status = "no grade evidence"
            else:
                # Laser ground is the lower surface below a bridge. The
                # first return over a tunnel is unrelated to the tunnel floor.
                if h.kind == "ground" and np.isfinite(g):
                    laser_errors.append(abs(t - g))
                if l.kind == "ground" and np.isfinite(g):
                    laser_errors.append(abs(b - g))
                errors.append([abs(t - ref_h), abs(b - ref_l), abs((t - b) - (ref_h - ref_l))])
                foot = l.foot or l.tags["highway"] == "pedestrian"
                clearances[foot].append(clearance)
                # Select on the references alone, before comparing with the mesh.
                # A low distance + heading cost on both ways also excludes
                # missing paths that matched a parallel street across the block.
                costs = [np.interp(w.line.project(p), w.s, w.cost) for w in (h, l)]
                if max(costs) <= 3 and ref_h - ref_l >= (2 if foot else 3.5):
                    close.append(errors[-1])
                status = "separate" if t - b > 2.5 and clearance >= (2 if foot else 3.5) else "review"
            row = [
                group + 1,
                round(s),
                round(p.distance(route)),
                round(p.x, 2),
                round(p.y, 2),
                h.osm,
                l.osm,
                h.name,
                l.name,
                h.kind,
                l.kind,
            ]
            row += [round(float(x), 2) for x in (t, b, ref_h, ref_l, t - b, clearance, g, v)] + [status]
            writer.writerow(row)
            if status == "review":
                print(row)
    print(len(errors), "separated candidates,", len(groups), "viewpoints")
    print(
        "absolute errors vs raw nearest directional NVDB fix (median, p95, max) upper, lower, separation",
        np.percentile(errors, [50, 95, 100], axis=0).round(2),
    )
    print("ground crossings vs DTM", np.percentile(laser_errors, [50, 95, 100]).round(2))
    if close:
        print(len(close), "close, ordered NVDB pairs", np.percentile(close, [50, 95, 100], axis=0).round(2))
    for foot, values in clearances.items():
        if values:
            print(len(values), "path" if foot else "motor", "minimum free height", round(min(values), 2))
    return groups


def compare(before, scene, laser, groups, out):
    """Orthographic studies from the exported geometry. One view covers a
    180 m square, including all the crossings assigned to that view.
    """

    def camera(model):
        meshes, colours = [], []
        for name, mesh in model.geometry.items():
            if name.startswith("barrier"):
                continue
            if name.startswith("roads"):
                colour = (79, 90, 105)
            elif name.startswith("span_deck"):
                colour = (195, 124, 57)
            elif name.startswith("water"):
                colour = (52, 106, 149)
            elif name.startswith(("buildings", "landmark")):
                colour = (181, 170, 155)
            else:
                colour = (204, 215, 216)
            meshes.append(mesh)
            colours.append(np.tile(np.uint8(colour), (len(mesh.faces), 1)))
        model = trimesh.util.concatenate(meshes)
        tree = RayMeshIntersector(model, scale_to_box=False)
        paint = np.concatenate(colours)

        def render(x, y, size):
            origin = np.stack([x, np.full_like(x, 200.0), -y], 1)
            d = np.zeros_like(origin)
            d[:, 1] = -1
            tri, i, pos = tree.intersects_id(origin, d, return_locations=True, multiple_hits=False)
            height = np.zeros(len(x))
            colour = np.zeros((len(x), 3))
            colour[i] = paint[tri]
            height[i] = pos[:, 1]
            return shade(height, colour, size)

        return render

    def shade(z, col, size):
        dy, dx = np.gradient(z.reshape(size, size))
        lit = np.clip(0.87 - 0.28 * (dx + dy), 0.35, 1.18)
        return Image.fromarray(np.clip(col.reshape(size, size, 3) * lit[:, :, None], 0, 255).astype("uint8"))

    old = camera(trimesh.load_scene(before, process=False))
    new = camera(scene)
    size = 180
    sheets = []
    for i, p in enumerate(groups):
        if i % 24 == 0:
            page = Image.new("RGB", (3 * (3 * size + 8), 8 * (size + 25) + 36), (16, 25, 35))
            sheets.append(page)
            draw = ImageDraw.Draw(page)
            draw.text(
                (8, 8),
                "Kristiansand    /    Original GLB     •     Current GLB (amber decks)     •     Kartverket DOM, 1 m     /    © Kartverket CC BY 4.0, © OpenStreetMap contributors, Statens vegvesen, Entur",
                fill="white",
            )
        x, y = np.meshgrid(p.x + np.arange(-size / 2, size / 2), p.y - np.arange(-size / 2, size / 2))
        x, y = x.ravel(), y.ravel()
        g = laser.ground(x, y)
        h = laser.height(x, y)
        col = np.where((g < 0.25)[:, None], [50, 115, 160], [202, 210, 200])
        col = np.where((h > 2)[:, None], [121, 165, 132], col)
        left = (i % 3) * (3 * size + 8)
        row = (i % 24 // 3) * (size + 25) + 32
        draw.text(
            (left + 3, row),
            f"#{i + 1:03}    M1 {route.project(p):.0f} m    /    east {p.x:.0f}    north {p.y:.0f}",
            fill="white",
        )
        for n, img in enumerate([old(x, y, size), new(x, y, size), shade(np.nan_to_num(g + h), col, size)]):
            page.paste(img, (left + n * size, row + 17))
    for i, page in enumerate(sheets):
        page.save(out / f"crossings-{i + 1}.png")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--before")
    parser.add_argument("--out", type=Path, default=Path("/tmp/city-audit"))
    args = parser.parse_args()
    args.out.mkdir(parents=True, exist_ok=True)
    scene = trimesh.load_scene("game/assets/city.glb", process=False)
    road = scene_mesh(scene, ("roads", "span_deck"))
    laser = Laser()
    survey = levels.Survey(ROUTE["origin"])
    data = json.load(open("game/data/route.json"))
    audit_route(scene, road, data, survey, laser)
    sight_lines(scene, data)
    ways = levels.ways_in(OSM, line_of, route, ROAD_WIDTH, MAP_WIDTH)
    checks = levels.crossings(ways, route, MAP_WIDTH)
    along = np.arange(len(data["path"])) * 10.0
    along[-1] = data["length_m"]
    levels.fit(ways, survey, laser, checks, route, along, data["heights"])
    groups = audit_crossings(scene, road, checks, args.out, laser)
    if args.before:
        compare(args.before, scene, laser, groups, args.out)


if __name__ == "__main__":
    main()
