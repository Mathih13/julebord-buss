"""Low-poly landmarks built in the local axes of their OSM footprints.

The large volumes, ridgelines and tower positions follow the 1 m surface
model. Repeated bays, trim, towers and glazing are stylised from photos.
No textures or external models.
"""

import math

import numpy as np
from shapely.geometry import Polygon

SNOW = (0.87, 0.92, 0.98)
GLASS = (0.08, 0.17, 0.23)
SLATE = (0.17, 0.21, 0.24)
IRON = (0.24, 0.27, 0.30)
BRICK = (0.56, 0.22, 0.13)
STONE = (0.64, 0.62, 0.56)
IVORY = (0.89, 0.85, 0.73)
COPPER = (0.19, 0.48, 0.42)
GOLD = (1.0, 0.65, 0.16)
LIGHT = (1.0, 0.78, 0.46)
WHITE = (0.9, 0.92, 0.92)


class Frame:
    def __init__(self, mesh, poly, ground):
        self.mesh = mesh
        corners = np.asarray(poly.minimum_rotated_rectangle.exterior.coords)[:4]
        axis = max(np.diff(corners, axis=0), key=np.linalg.norm)
        axis = axis / np.linalg.norm(axis)
        if axis[0] < 0:
            axis = -axis
        self.matrix = np.array([axis, [-axis[1], axis[0]]])
        self.centre = corners.mean(axis=0)
        self.ground = ground

    def point(self, x, y):
        return self.centre + np.array([x, y]) @ self.matrix

    def coord(self, x, y, h):
        east, north = self.point(x, y)
        return east, self.ground + h, -north

    def panel(self, points, colour, normal):
        nx, ny = self.matrix.T @ normal[:2]
        pts = [self.coord(*p) for p in points]
        for a, b in zip(pts[1:], pts[2:]):
            self.mesh.tri(pts[0], a, b, colour, (nx, normal[2], -ny))

    def block(self, x, y, wide, deep, low, high, colour, roof=SNOW):
        p = Polygon(
            [self.point(x + dx * wide / 2, y + dy * deep / 2) for dx, dy in ((1, 1), (-1, 1), (-1, -1), (1, -1))]
        )
        self.mesh.extrude(p, lambda *_: self.ground + low, lambda *_: self.ground + high, colour)
        self.mesh.flat(p, self.ground + high, roof)

    def gable(self, x, y, wide, deep, eave, ridge, colour, cross=False):
        def xyz(a, b, h):
            return (x + b, y + a, h) if cross else (x + a, y + b, h)

        for side in (-1, 1):
            a, b = side * wide / 2, side * deep / 2
            self.panel(
                [xyz(a, -deep / 2, eave), xyz(a, deep / 2, eave), xyz(a, 0, ridge)],
                colour,
                (0, side, 0) if cross else (side, 0, 0),
            )
            self.panel(
                [xyz(-wide / 2, b, eave), xyz(wide / 2, b, eave), xyz(wide / 2, 0, ridge), xyz(-wide / 2, 0, ridge)],
                SNOW,
                (0, 0, 1),
            )

    def spire(self, x, y, radius, low, high):
        for i in range(8):

            def point(j, h, r):
                angle = math.pi * (j + 0.5) / 4
                return (x + math.cos(angle) * r, y + math.sin(angle) * r, h)

            self.panel([point(i, low, radius), point(i + 1, low, radius), (x, y, high)], COPPER, (0, 0, 1))
        if radius > 2:
            self.block(x, y, 0.16, 0.16, high - 0.4, high + 1.9, GOLD, GOLD)
            self.block(x, y, 1.2, 0.16, high + 0.9, high + 1.05, GOLD, GOLD)

    def arch(self, x, y, w, bottom, top, side, colour=GLASS, front=False):
        # Arched aperture with a pale stone surround and a central mullion.
        def face(width, base, peak, offset, c):
            r = width / 2
            arc = [(-r, base), (r, base)] + [
                (r * math.cos(a), peak - r + r * math.sin(a)) for a in np.linspace(0, math.pi, 8)
            ]
            if front:
                self.panel([(x + offset * side, y + u, h) for u, h in arc], c, (side, 0, 0))
            else:
                self.panel([(x + u, y + offset * side, h) for u, h in arc], c, (0, side, 0))

        face(w + 0.34, bottom - 0.15, top + 0.18, 0.04, IVORY)
        face(w, bottom, top, 0.09, colour)
        face(0.09, bottom, top - 0.12, 0.14, IVORY)


def cathedral(f):
    f.block(-1, 0, 55, 14, -3, 14, STONE)
    f.gable(-1, 0, 55.6, 14.6, 14, 23, STONE)
    f.block(-7, 0, 14, 38, -2, 13.8, STONE)
    f.gable(-7, 0, 38.5, 14.5, 13.8, 22.8, STONE, True)
    for side in (-1, 1):
        f.block(11, side * 9, 23, 5, -2, 10.6, STONE)
        for i in range(5):
            x = 1 + i * 4.4
            f.arch(x + 2, side * 11.5, 1.75, 2.8, 9.4, side)
            f.block(x, side * 11.8, 0.7, 1.1, -0.6, 11.8, IVORY)
        for j in (-1, 0, 1):
            f.arch(-7 + j * 3.3, side * 19, 2.1, 3.1, 13.2, side)
    f.block(23.6, 0, 11.2, 11.2, -2, 34, STONE)
    for h in (12, 21, 33.8):
        f.block(23.6, 0, 11.9, 11.9, h, h + 0.55, IVORY)
    for a in (-1, 1):
        for b in (-1, 1):
            x, y = 23.6 + 5.2 * a, 5.2 * b
            f.block(x, y, 1.4, 1.4, -1, 36, IVORY)
            f.spire(x, y, 1.28, 36, 41)
        for u in (-2, 0, 2):
            f.arch(23.6 + u, a * 5.6, 1.15, 23, 31.5, a)
            f.arch(23.6 + a * 5.6, u, 1.15, 23, 31.5, a, front=True)
        f.arch(23.6, a * 5.6, 3.8, 0.1, 9.4, a, SLATE)
        for radius, shift, colour in ((1.95, 5.72, GOLD), (1.65, 5.78, SLATE)):
            f.panel(
                [
                    (23.6 + radius * math.cos(t), a * shift, 18 + radius * math.sin(t))
                    for t in np.arange(12) * math.pi / 6
                ],
                colour,
                (0, a, 0),
            )
        f.block(23.6, a * 5.85, 0.15, 0.1, 17.8, 19.38, GOLD, GOLD)
        f.block(24.1, a * 5.85, 1.1, 0.1, 17.93, 18.1, GOLD, GOLD)
    # Gabled clock face towards Torvet.
    f.panel([(29.26, -4.9, 32.2), (29.26, 4.9, 32.2), (29.26, 0, 40.5)], STONE, (1, 0, 0))
    for radius, shift, colour in [(2.1, 29.34, GOLD), (1.85, 29.38, SLATE)]:
        f.panel(
            [(shift, radius * math.cos(t), 34 + radius * math.sin(t)) for t in np.arange(20) * math.pi / 10],
            colour,
            (1, 0, 0),
        )
    f.block(29.46, 0, 0.1, 0.14, 33.9, 35.52, GOLD, GOLD)
    f.block(29.46, -0.58, 0.1, 1.24, 33.92, 34.09, GOLD, GOLD)
    for side in (-1, 1):
        f.arch(29.2, side * 2.85, 1.45, 12.8, 18.7, 1, front=True)
    f.arch(29.2, 0, 4.4, 0, 10.5, 1, SLATE, True)
    f.spire(23.6, 0, 6.3, 34, 68)


def town_hall(f):
    f.block(0, 0, 27.8, 14.3, -2, 10.1, BRICK)
    f.block(0, 0, 28, 14.6, -1, 0.85, STONE)
    f.block(0, 0, 28.6, 15, 10, 10.45, SLATE)
    # Low hipped roof, two brick chimneys and the centre doorway on Torvet.
    for side in (-1, 1):
        f.panel([(-14.3, side * 7.5, 10.45), (14.3, side * 7.5, 10.45), (8, 0, 14), (-8, 0, 14)], SNOW, (0, 0, 1))
        f.panel([(14.3 * side, -7.5, 10.45), (14.3 * side, 7.5, 10.45), (8 * side, 0, 14)], SNOW, (0, 0, 1))
        f.block(6 * side, 0, 1.3, 1.2, 12, 15.5, BRICK)
        for i in range(-3, 4):
            x = i * 3.67
            f.arch(x, 7.15 * side, 1.42, 5.85, 8.95, side, LIGHT if i % 3 == 1 else GLASS)
            f.arch(x, 7.15 * side, 1.42 if i else 2.65, 1.35 if i else 0.2, 4.4, side, SLATE if i == 0 else GLASS)
        for i in range(-2, 3):
            f.arch(13.9 * side, i * 2.5, 1.15, 5.85, 8.95, side, GLASS, True)
        for i in range(3):
            f.block(0, side * (7.6 + i * 0.44), 4.6, 0.48, -0.8, 0.38 - 0.11 * i, STONE, STONE)


def oddernes(f):
    f.block(1, 0, 35, 12, -2, 6.4, IVORY)
    f.gable(1, 0, 35.5, 12.6, 6.4, 12, IVORY)
    f.block(-14.6, 0, 8.2, 8.2, -2, 15.8, WHITE)
    f.block(-14.6, 0, 9, 9, 15.4, 16, SLATE)
    f.spire(-14.6, 0, 4.25, 16, 30)
    f.arch(-18.7, 0, 1.4, 10.5, 14.6, -1, SLATE, True)
    f.arch(-18.7, 0, 2.1, 0.0, 3.6, -1, SLATE, True)
    for side in (-1, 1):
        for i in range(6):
            f.arch(-7 + i * 4.4, side * 6, 1.45, 1.4, 5.8, side)
        f.arch(-14.6, side * 4.1, 1.35, 12.5, 14.9, side, SLATE)


def terminal(f):
    f.block(0, 0, 45, 6.4, -2, 4.0, GLASS)
    f.block(0, 0, 47, 10, 3.8, 4.8, STONE)
    for x in np.linspace(-22, 22, 12):
        f.block(x, 0, 0.19, 6.55, 0, 4, IRON)
        f.block(x, -4.3, 0.18, 0.18, -1, 3.85, IRON)
    for side in (-1, 1):
        f.block(0, 3.25 * side, 44, 0.09, 3.25, 3.39, LIGHT, LIGHT)


def kilden(f):
    f.block(0, 6, 92, 58, -3, 20, SLATE)
    f.block(0, -25, 92, 7, -1, 18, GLASS)

    # The timber canopy folds over the west-facing glass foyer.
    def fold(x):
        return 12 + 3.9 * math.cos(x / 9) + 1.7 * math.sin(x / 5)

    for x in range(-46, 46, 2):
        f.panel(
            [(x, -35, fold(x)), (x + 2, -35, fold(x + 2)), (x + 2, -35, 21), (x, -35, 21)],
            (0.72, 0.34, 0.12),
            (0, -1, 0),
        )
        f.panel(
            [(x, -35, fold(x)), (x + 2, -35, fold(x + 2)), (x + 2, -28, fold(x + 2) - 3), (x, -28, fold(x) - 3)],
            (0.61, 0.29, 0.12),
            (0, -1, -1),
        )
    f.block(0, -20, 93, 31, 20, 21, SLATE)


def campus(f):
    f.block(-31, 0, 24, 24, -2, 34, BRICK)
    f.block(-31, -12, 17, 1, -1, 34, GLASS)
    for h in range(4, 34, 4):
        f.block(-31, 0, 24.5, 24.5, h, h + 1.65, GLASS, IRON)
    f.block(-31, 0, 24.8, 24.8, 34, 35, IRON)


def striped(f, poly, top, colour, bands):
    """Wrap the measured outline, including setbacks and courtyards."""
    base = f.ground
    floor = -8
    for limit, paint in bands + [(top, colour)]:
        if limit > floor:
            f.mesh.extrude(poly, lambda *_: base + floor, lambda *_: base + limit, paint)
            floor = limit
    f.mesh.flat(poly, base + floor, SNOW)


NAMES = {
    173829550: "domkirke",
    109896210: "raadhus",
    174803002: "oddernes",
    938141355: "rutebilstasjon",
    273362400: "kilden",
    146806628: "uia",
    9407884: "sorlandssenteret",
    36911274: "fergeterminal",
    1542884974: "studentsenter",
    295737839: "gimlehallen",
    303637962: "kunnskapsparken",
}


def build(mesh, poly, osm, base):
    f = Frame(mesh, poly, base)
    special = {173829550: cathedral, 109896210: town_hall, 174803002: oddernes, 938141355: terminal, 273362400: kilden}
    if osm in special:
        special[osm](f)
    elif osm == 9407884:
        striped(f, poly, 14, WHITE, [(1.5, IRON), (5.6, GLASS), (7.5, WHITE), (11.3, GLASS)])
        # Recessed shopping galleries, mullions and broad white frames.
        for a, b in zip(poly.exterior.coords, list(poly.exterior.coords)[1:]):
            dist = math.dist(a, b)
            if dist < 9:
                continue
            for x, y in np.linspace(a, b, math.ceil(dist / 5), endpoint=False):
                u, v = (np.array([x, y]) - f.centre) @ f.matrix.T
                f.block(u, v, 0.38, 0.38, -1, 13, WHITE)
        for u, v in [(-100, -103), (84, -23), (211, -29)]:
            f.block(u, v, 26, 8, -2, 15, GLASS)
            f.block(u, v, 29, 9, 14.4, 15.4, WHITE)
    elif osm == 36911274:
        striped(f, poly, 13, WHITE, [(3, STONE), (5.7, GLASS), (8.4, WHITE), (11, GLASS)])
    elif osm == 295737839:
        striped(f, poly, 11, IRON, [(6.5, BRICK), (8.6, GLASS)])
        f.block(-19, 9, 55, 43, 10, 15, SLATE)
    else:
        top = {146806628: 17, 1542884974: 19, 303637962: 13}[osm]
        bands = []
        for h in range(3, top, 4):
            bands.extend([(h, BRICK), (h + 1.6, GLASS)])
        striped(f, poly, top, BRICK, bands)
        if osm == 146806628:
            campus(f)
