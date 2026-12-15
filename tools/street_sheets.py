#!/usr/bin/env python3
"""Local contact sheets only. Requires ImageMagick 7 and DejaVu Sans."""

import argparse
import csv
import json
import subprocess
from pathlib import Path

PLACES = (
    308,
    352,
    780,
    939,
    1660,
    1736,
    2559,
    2897,
    3321,
    3391,
    3508,
    3646,
    3987,
    4109,
    4634,
    4726,
    4793,
    4833,
    4937,
    5138,
    5217,
    5433,
    5590,
    5830,
    6014,
    6434,
    6534,
    7016,
    7079,
    7143,
    7306,
    7555,
    7851,
    8302,
    9087,
    9541,
    10088,
    10336,
    10639,
    11443,
    11942,
    12323,
    12646,
    13556,
    14972,
    15793,
    16240,
    16602,
)


def sheets(views, folder, full):
    with open("tools/streets.csv") as f:
        streets = list(csv.DictReader(f))
    survey = json.loads(Path("tools/survey.json").read_text())
    directions = {row[k]: k for row in survey["matches"] for k in ("out", "back")}
    photos = sorted(survey["photos"], key=lambda p: p["m"])
    if not full:
        photos = [p for p in photos if p["m"] in PLACES and p["view"] == "road"]
        if [p["m"] for p in photos] != list(PLACES):
            raise SystemExit("Camera selection changed. Update PLACES or use --all.")
    folder.mkdir(exist_ok=True, parents=True)
    for start in range(0, len(photos), 8):
        rows = []
        for p in photos[start : start + 8]:
            m = p["m"]
            name = next(s["place"] for s in streets if int(s["from_m"]) <= m < int(s["to_m"]))
            file = p["id"] + ".jpg"
            where = f"{m:,} m   /   {name}   /   {directions[p['id']]}".replace(",", " ")
            if p["view"] != "road":
                where += "  ·  " + p["view"]
            rows.extend(
                ["-label", f"Vegbilder    /    {p['date']}    /    {p['heading']:.0f}°", Path("data/street") / file]
            )
            rows.extend(["-label", where, views / file])
        page = start // 8 + 1
        title = f"M1  ·  {page:02}      Statens vegvesen  ·  Vegbilder (NLOD)      Siste Buss"
        path = folder / f"{'all' if full else 'M1'}-{page:02}.png"
        subprocess.run(
            [
                "magick",
                "montage",
                "-define",
                "jpeg:size=1152x648",
                "-background",
                "#101b2d",
                "-font",
                "DejaVu-Sans",
                "-fill",
                "#e2efff",
                "-pointsize",
                "17",
                "-title",
                title,
                *rows,
                "-tile",
                "2x",
                "-geometry",
                "576x324+5+7",
                "-strip",
                "-depth",
                "8",
                path,
            ],
            check=True,
        )
        print(path, flush=True)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("views", type=Path)
    parser.add_argument("folder", type=Path)
    parser.add_argument("--all", action="store_true", help="include both directions and rejected views")
    args = parser.parse_args()
    sheets(args.views, args.folder, args.all)
