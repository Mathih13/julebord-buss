"""Common projections and open-data inputs for the map build and its independent mesh audit."""

import glob
import json
import math
import os
import numpy as np
import pyproj
from shapely.geometry import LineString

ROUTE = json.load(open("data/m1_route.json"))
OSM = json.load(open("data/kristiansand.osm.json"))["elements"]
MAP_WIDTH = 900  # Metres of land and road drawn either side.
ROAD_WIDTH = {
    "motorway": 16,
    "trunk": 14,
    "primary": 13,
    "secondary": 12,
    "tertiary": 11,
    "motorway_link": 9,
    "trunk_link": 9,
    "primary_link": 9,
    "secondary_link": 9,
    "unclassified": 10,
    "residential": 9,
    "pedestrian": 8,
    "living_street": 8,
    "service": 5,
}
lat0, lon0 = ROUTE["origin"]["lat"], ROUTE["origin"]["lon"]
K = math.pi / 180 * 6371000
xy = lambda g: ((g["lon"] - lon0) * K * math.cos(lat0 * math.pi / 180), (g["lat"] - lat0) * K)
line_of = lambda geom: [xy(g) for g in geom if g]

path = ROUTE["path"]
route = LineString(path)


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
