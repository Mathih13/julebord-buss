#!/usr/bin/env -S uv run --script
# /// script
# dependencies = ["pyproj", "tifffile", "imagecodecs", "numpy", "shapely>=2.1"]
# ///
"""Download Kartverket's 1 m surface (DOM) and terrain (DTM) models along the route into data/elevation/.
Run from the repo root. Finished tiles are kept, so a failed run can simply run again.
Each tile stores `height` (DOM minus DTM, so buildings and trees) and `ground` (DTM), in UTM 33."""
import concurrent.futures, io, json, math, os, time, urllib.parse, urllib.request
import numpy as np, pyproj, tifffile
from shapely.geometry import LineString, box

TILE = 1000  # Metres. 3000 m requests fail with 502 even though the service lists a 4096 pixel limit.
WIDTH = 950  # Metres either side of the route.
OUT = "data/elevation"
os.makedirs(OUT, exist_ok=True)

route = json.load(open("data/m1_route.json"))
lat0, lon0 = route["origin"]["lat"], route["origin"]["lon"]
K = math.pi / 180 * 6371000
to_utm = pyproj.Transformer.from_crs(4326, 25833, always_xy=True)
utm = [to_utm.transform(lon0 + x / (K * math.cos(lat0 * math.pi / 180)), lat0 + y / K) for x, y in route["path"]]
corridor = LineString(utm).buffer(WIDTH)
e0, n0, e1, n1 = corridor.bounds
tiles = [(e, n) for e in range(int(e0 // TILE) * TILE, int(e1) + 1, TILE) for n in range(int(n0 // TILE) * TILE, int(n1) + 1, TILE)
         if corridor.intersects(box(e, n, e + TILE, n + TILE))]
print(len(tiles), "tiles", flush=True)


def grid(service, e, n):
    query = urllib.parse.urlencode({"bbox": f"{e},{n},{e + TILE},{n + TILE}", "bboxSR": 25833, "imageSR": 25833,
                                    "size": f"{TILE},{TILE}", "format": "tiff", "pixelType": "F32",
                                    "interpolation": "RSP_NearestNeighbor", "f": "image"})
    url = f"https://hoydedata.no/arcgis/rest/services/{service}/ImageServer/exportImage?{query}"
    for attempt in range(5):
        try:
            req = urllib.request.Request(url, headers={"User-Agent": "julebord-buss-game/0.1"})
            return tifffile.imread(io.BytesIO(urllib.request.urlopen(req, timeout=120).read())).astype(np.float32)
        except Exception as error:
            print(f"{service} {e},{n}: {str(error)[:70]}", flush=True)
            time.sleep(5 * (attempt + 1))
    raise RuntimeError(f"gave up on {e},{n}")


def fetch(tile):
    e, n = tile
    path = f"{OUT}/{e}_{n}.npz"
    if not os.path.exists(path):
        dom, dtm = grid("NHM_DOM_25833", e, n), grid("NHM_DTM_25833", e, n)
        assert dom.shape == (TILE, TILE), dom.shape
        np.savez_compressed(path + ".tmp.npz", height=(dom - dtm).astype(np.float16), ground=dtm.astype(np.float16))
        os.replace(path + ".tmp.npz", path)
    return tile


with concurrent.futures.ThreadPoolExecutor(2) as pool:
    for i, t in enumerate(pool.map(fetch, tiles)):
        print(f"{i + 1}/{len(tiles)} {t}", flush=True)
print("done", sum(os.path.getsize(f"{OUT}/{f}") for f in os.listdir(OUT)) // 1000000, "MB")
