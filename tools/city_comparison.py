#!/usr/bin/env -S uv run --script
# /// script
# dependencies = ["shapely>=2.1", "trimesh", "embreex", "numpy", "pyproj", "pillow"]
# ///
"""Compose the two renders from city_views.gd with the laser surface from the same camera."""

import argparse
import re
from pathlib import Path

import numpy as np
import trimesh
from PIL import Image, ImageDraw, ImageFont
from trimesh.ray.ray_pyembree import RayMeshIntersector
from city_data import Laser

W, H = 448, 252
PLACES = {
    "trekanten": "Trekanten",
    "vesterbrua": "Vesterbrua",
    "harbour": "Havna",
    "terminal": "Rutebilstasjonen",
    "cathedral": "Domkirken",
    "town_hall": "Rådhuset",
    "kilden": "Kilden",
    "otra": "Lundsbroa",
    "oddernes": "Oddernes kirke",
    "campus": "Universitetet i Agder",
    "university_stop": "Universitetet",
    "varodd": "Varoddbrua",
    "hanes": "Håneskrysset",
    "mall": "Sørlandssenteret",
}


def reference(laser, eye, target):
    # Project the unmodified first return as a continuous height field.
    # Trees and cars remain in the surface. It cannot see under a bridge.
    radius = 420 if np.linalg.norm(eye - target) > 200 else 265
    x, z = np.meshgrid(*[np.arange(v - radius, v + radius + 1) for v in target[[0, 2]]])
    size = x.shape[1]
    x, z = x.ravel(), z.ravel()
    ground = laser.ground(x, -z)
    rise = laser.height(x, -z)
    verts = np.column_stack([x, np.nan_to_num(ground + rise), z])
    start = np.arange(len(x)).reshape(size, size)[:-1, :-1].ravel()[:, None]
    triangles = np.vstack([start + [0, size, 1], start + [1, size, size + 1]])
    mesh = trimesh.Trimesh(verts, triangles, process=False)
    forward = target - eye
    forward /= np.linalg.norm(forward)
    side = np.cross(forward, [0, 1, 0])
    side /= np.linalg.norm(side)
    up = np.cross(side, forward)
    u, v = np.meshgrid(np.arange(W) + 0.5 - W / 2, H / 2 - np.arange(H) - 0.5)
    rays = forward * (0.5 * H / np.tan(np.radians(27))) + u.reshape(-1, 1) * side + v.reshape(-1, 1) * up
    tri, idx, pos = RayMeshIntersector(mesh).intersects_id(
        np.tile(eye, (len(rays), 1)), rays, multiple_hits=False, return_locations=True
    )
    base = triangles[tri, 0]
    rgb = np.where((rise[base] > 2)[:, None], [202, 183, 149], [155, 186, 166])
    rgb = np.where((verts[base, 1] < 0.25)[:, None], [56, 114, 156], rgb)
    light = np.clip(0.62 + mesh.face_normals[tri] @ [-0.36, 0.38, -0.55], 0.36, 1.14)
    sky = np.array([178, 206, 224])
    colour = np.tile(sky, (len(rays), 1))
    fog = np.exp(-np.linalg.norm(pos - eye, axis=1) / 620)
    colour[idx] = sky + (rgb * light[:, None] - sky) * fog[:, None]
    return Image.fromarray(colour.reshape(H, W, 3).astype("uint8"))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("renders", type=Path)
    parser.add_argument("output", type=Path)
    args = parser.parse_args()
    laser = Laser()
    script = Path("tools/city_views.gd").read_text()
    cameras = {}
    for key, eye, target in re.findall(r'"(\w+)": \[Vector3\((.*?)\), Vector3\((.*?)\)\]', script):
        cameras[key] = [np.fromstring(s, sep=",") for s in [eye, target]]
    page = Image.new("RGB", (3 * (W + 8) + 24, 153 + (H + 42) * len(PLACES)), "#111e29")
    ink = ImageDraw.Draw(page)

    def label(x, y, text, size, colour="#f1f6ff"):
        ink.text(
            (x, y),
            text,
            fill=colour,
            font=ImageFont.truetype("game/assets/third_party/google-fonts/barlow/Barlow-SemiBold.ttf", size),
        )

    label(16, 10, "Kristiansand    /    M1", 31)
    label(
        16,
        51,
        "Daylight geometry study     |     The laser view includes roofs, vehicles and trees. Overhangs appear solid.",
        17,
    )
    for i, caption in enumerate(
        ["01    Original city", "02    Updated city", "03    Kartverket laser surface   /   1 m"]
    ):
        label(16 + i * (W + 8), 84, caption, 18, "#ffc583")
    for n, (key, name) in enumerate(PLACES.items()):
        y = 111 + n * (H + 42)
        label(16, y, name, 18)
        for i, state in enumerate(["before", "after"]):
            img = Image.open(args.renders / f"{key}-{state}.png").resize((W, H), Image.Resampling.LANCZOS)
            page.paste(img, (16 + i * (W + 8), y + 30))
        page.paste(reference(laser, *cameras[key]), (16 + 2 * (W + 8), y + 30))
    label(
        16,
        page.height - 34,
        "© Kartverket CC BY 4.0    /    © OpenStreetMap contributors ODbL    /    Statens vegvesen and Entur NLOD",
        15,
    )
    page.save(args.output)


if __name__ == "__main__":
    main()
