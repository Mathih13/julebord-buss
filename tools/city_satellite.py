#!/usr/bin/env -S uv run --script
# /// script
# dependencies = ["shapely>=2.1", "rasterio", "numpy", "pyproj", "pillow"]
# ///
"""Add a coarse, same-extent Sentinel-2 reference beside the audit_city.py images.
Uses one true-colour window over the whole corridor. For visual review only.
"""

import argparse
import csv
from pathlib import Path
import numpy as np
import pyproj
import rasterio
from rasterio.warp import transform_bounds
from PIL import Image, ImageDraw, ImageFont
from city_data import K, lon0, lat0

URL = (
    "https://sentinel-cogs.s3.us-west-2.amazonaws.com/sentinel-s2-l2a-cogs/"
    "32/V/MK/2026/7/S2C_32VMK_20260715_0_L2A/TCI.tif"
)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("folder", type=Path, help="Output directory from audit_city.py --before")
    folder = parser.parse_args().folder
    with rasterio.Env(GDAL_DISABLE_READDIR_ON_OPEN="EMPTY_DIR"), rasterio.open(URL) as src:
        win = src.window(*transform_bounds("EPSG:4326", src.crs, 7.94, 58.114, 8.156, 58.19))
        win = win.round_offsets().round_lengths()
        sat = src.read(window=win).transpose(1, 2, 0)
        pixel = ~src.window_transform(win)
        project = pyproj.Transformer.from_crs(4326, src.crs, always_xy=True)
    inks = ImageFont.truetype("game/assets/third_party/google-fonts/barlow/Barlow-SemiBold.ttf", 15)
    rows = {}
    with (folder / "crossings.csv").open() as f:
        for row in csv.DictReader(f):
            rows.setdefault(int(row["view"]), row)
    sheets = [Image.open(folder / f"crossings-{x + 1}.png") for x in range((len(rows) + 23) // 24)]
    for first in range(0, len(rows), 40):
        count = min(len(rows) - first, 40)
        img = Image.new("RGB", (4 * 416, 45 + (count + 3) // 4 * 127), "#111e29")
        d = ImageDraw.Draw(img)
        d.text(
            (8, 6),
            "Kristiansand   /   180 m     Original    |    Updated    |    Kartverket DOM 1 m    |    Sentinel-2 10 m      •      Contains modified Copernicus Sentinel data 2026   /   © Kartverket, OSM contributors, Statens vegvesen, Entur",
            fill="white",
            font=inks,
        )
        for k in range(first, first + count):
            r = rows[k + 1]
            x, y = float(r["east"]), float(r["north"])
            a, b = np.meshgrid(x + np.arange(-90, 90), y - np.arange(-90, 90))
            u, v = pixel * project.transform(lon0 + a / (K * np.cos(np.radians(lat0))), lat0 + b / K)
            area = Image.fromarray(sat[v.astype(int), u.astype(int)])
            left, top = (k % 3) * 548, (k % 24 // 3) * 205 + 49
            xx, yy = 8 + k % 4 * 416, 34 + k % 40 // 4 * 127
            d.text(
                (xx, yy),
                f"#{k + 1:03}    M1 {r['route_m']} m   /   {r['upper']}   /   {r['lower']}"[:54],
                fill="white",
                font=inks,
            )
            img.paste(sheets[k // 24].crop((left, top, left + 540, top + 180)).resize((300, 100)), (xx, yy + 19))
            img.paste(area.resize((100, 100)), (xx + 300, yy + 19))
        img.save(folder / f"satellite-{first // 40 + 1}.png")


if __name__ == "__main__":
    main()
