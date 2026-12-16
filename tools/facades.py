"""Building schedule. Explicit survey overrides take priority over tags and lidar.
The low nibble selects a facade family. The high nibble is the storey count.
255 remains the original unclassified palette. See ground_bake.gd.
"""

import csv
from pathlib import Path

TYPES = (
    "auto",
    "timber",
    "brick",
    "render",
    "ribbon",
    "glass",
    "block",
    "shed",
    "store",
    "highstreet",
    "garage",
    "school",
    "stone",
    "panel",
    "brickblock",
)
COLOURS = {
    "white": "eeeae1",
    "cream": "e9d8b7",
    "sand": "cbb899",
    "red": "973c30",
    "brick": "ac5441",
    "ochre": "d7974e",
    "slate": "50575e",
    "blue": "536b82",
    "pearl": "c8ced1",
    "graphite": "353c44",
    "olive": "808155",
    "grey": "949595",
    "pink": "e5bcae",
    "mint": "c1d6cc",
    "brown": "794c40",
    "steel": "637382",
}
with Path(__file__).with_name("facades.csv").open() as source:
    OVERRIDES = {int(row["osm"]): row for row in csv.DictReader(source)}


def schedule(osm, tags, poly, roof, paint, seed, chainage):
    row = OVERRIDES.get(osm, {})
    use = tags["building"]
    centre = 4100 <= chainage <= 5400
    if use in ("garage", "garages", "shed", "roof", "service", "parking", "storage_tank"):
        style, tint = "garage", "grey"
    elif use in ("industrial", "warehouse"):
        style, tint = "shed", ("steel", "grey", "pearl", "slate")[seed % 4]
    elif use == "retail" or tags.get("shop"):
        style, tint = ("highstreet", "cream") if centre else ("store", "pearl")
    elif use in ("school", "kindergarten", "university"):
        style, tint = "school", "brick"
    elif use in ("office", "commercial", "civic", "public", "hotel", "transportation"):
        style, tint = (
            ("render" if centre and poly.area < 350 else "ribbon"),
            ("sand", "pearl", "white", "grey")[seed % 4],
        )
    elif use in ("apartments", "dormitory") and (poly.area > 300 or roof["eave"] > 11):
        style, tint = ("brickblock", "brick") if seed % 4 == 0 else ("block", "pearl")
    elif poly.area < 330:
        style, tint = "timber", ("white", "white", "white", "cream", "pearl", "ochre", "red")[seed % 7]
    else:
        style, tint = "render", "cream"
    style = row.get("style") or style
    tint = row.get("paint") or tags.get("building:colour") or tint
    if tint in COLOURS:
        paint = tuple((v / 255) ** 2.2 for v in bytes.fromhex(COLOURS[tint]))
    if row.get("eave"):
        height = float(row["eave"])
        roof = dict(roof, eave=height, ridge=height + max(0, roof["ridge"] - roof["eave"]))
    if row.get("roof") == "flat":
        roof = {"eave": roof["eave"], "ridge": 0}
    try:
        floors = int(row.get("floors") or tags.get("building:levels", ""))
    except ValueError:
        floors = round(roof["eave"] / (5.4 if style in ("shed", "store", "garage") else 3.35))
    floors = max(1, min(floors, 14, int(roof["eave"] / 2.55)))
    return roof, (*paint, (floors * 16 + TYPES.index(style)) / 255)
