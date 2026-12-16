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


def station(f):
    # Three storeys, a narrow ridge parallel to the tracks and a projecting end bay.
    f.block(0, 0, 62, 11.6, -3, 10.9, IVORY)
    f.gable(0, 0, 63, 12.6, 10.9, 14.4, IVORY)
    for side in (-1, 1):
        for i in range(-7, 8):
            for h in (0.6, 4.5, 7.7):
                f.arch(4 * i, 5.8 * side, 1.6, h, h + 2.5, side)
        for i in (-1, 0, 1):
            for h in (0.5, 4.5, 7.7):
                f.arch(31 * side, i * 3, 1.7, h, h + 2.5, side, GLASS, True)
    f.block(24, -6.7, 13, 2.4, 3.1, 3.45, IRON)
    f.block(24, -7.9, 12, 0.12, 3.1, 3.2, LIGHT)


def bridge_house(f):
    # Red and cream masonry at Lundsbroa. Turn the gable towards the river.
    f.block(0, 0, 18.6, 12.2, -2, 9.1, BRICK)
    f.gable(0, 0, 19, 12.8, 9.1, 13.8, IVORY)
    for h in (0.45, 4.0, 8.6):
        f.block(0, 0, 18.9, 12.55, h, h + 0.32, IVORY)
    for side in (-1, 1):
        for i in range(-2, 3):
            for h in (0.92, 4.85):
                f.arch(i * 3.37, side * 6.1, 1.62, h, h + 2.95, side)
        for i in (-1, 0, 1):
            for h in (0.92, 4.85):
                f.arch(side * 9.3, i * 3.5, 1.76, h, h + 2.95, side, GLASS, True)
        f.arch(side * 9.3, 0, 1.65, 9.5, 11.94, side, GLASS, True)
        for x in (-8.85, 8.85):
            f.block(x, side * 5.76, 1.0, 1.0, 0, 9.1, IVORY)
            f.spire(x, side * 5.76, 0.83, 9.1, 11.2)


def sports_halls(f, poly, gym):
    if gym:
        # Gimlehallen, dark plinth, tall terracotta panels, clerestory and white ribs.
        terracotta = (0.64, 0.31, 0.18)
        striped(f, poly, 13.4, terracotta, [(2.25, IRON), (9, terracotta), (10.65, GLASS)])
        for a, b in zip(poly.exterior.coords, list(poly.exterior.coords)[1:]):
            if math.dist(a, b) < 5:
                continue
            for p in np.linspace(a, b, math.ceil(math.dist(a, b) / 6), endpoint=False):
                u, v = (p - f.centre) @ f.matrix.T
                f.block(u, v, 0.24, 0.24, 2.2, 13.6, IVORY)
        f.block(-19, 9, 55, 43, 12, 15, SLATE)
        f.block(48, 37.7, 17, 3, -1, 5.6, GLASS)
        f.block(48, 39, 20, 5, 5.4, 5.86, IRON)
        f.block(48, 41.52, 19, 0.12, 5.38, 5.5, LIGHT)
    else:
        # Long low hall behind the stop. Curved metal roof and glazed entrance return.
        striped(f, poly, 7.6, SLATE, [(2.8, BRICK), (4.9, GLASS)])
        for v in range(-20, 20, 4):

            def roof(y):
                return 7.6 + 3.8 * (1 - (y / 20) ** 2)

            f.panel(
                [(-47, v, roof(v)), (51, v, roof(v)), (51, v + 4, roof(v + 4)), (-47, v + 4, roof(v + 4))],
                SNOW,
                (0, 0, 1),
            )
            for x in (-47, 51):
                f.panel([(x, v, 7.55), (x, v, roof(v)), (x, v + 4, roof(v + 4)), (x, v + 4, 7.55)], IRON, (x, 0, 0))
        f.block(53, 0, 5.6, 25, -1, 6.4, GLASS)
        f.block(55, 0, 5, 26, 6.4, 6.92, SLATE)
        for v in range(-12, 13, 3):
            f.block(55.9, v, 0.32, 0.26, -1, 6.6, IRON)
        f.block(57.5, 0, 0.1, 24, 6.3, 6.42, LIGHT)


def retail(f, poly, osm):
    if osm == 1211532815:
        # Freestanding fuel canopy at Skibåsen. Keep its forecourt open.
        for x in (-3, 3):
            f.block(x, 0, 0.58, 0.64, -1, 4.8, IRON)
            f.block(x, 0, 1.9, 1.1, -1, 1.8, WHITE)
            f.block(x, 0, 2.0, 1.2, 1.25, 1.5, SLATE)
        f.block(0, 0, 12, 8, 4.5, 5.3, WHITE)
        f.block(0, 0, 12.12, 8.12, 4.7, 4.9, LIGHT)
    elif osm == 937953531:
        # Rounded five-storey corner facing the Lumberkrysset approach.
        bands = [(0.55, IRON), (3.9, GLASS), (4.4, IRON)]
        for level in range(4):
            y = 4.4 + level * 3.06
            bands += [(y + 0.91, WHITE), (y + 2.54, GLASS), (y + 3.06, STONE)]
        striped(f, poly, 17.2, WHITE, bands)
        f.block(26, 36, 14, 2, 3.6, 4.1, IRON)
        for u in range(19, 34, 3):
            f.block(u, 36, 0.35, 0.34, -1, 3.7, STONE)
    elif osm == 935717452:
        striped(
            f,
            poly,
            14.5,
            IRON,
            [(4.2, SLATE), (4.7, STONE), (7.2, GLASS), (8.6, IRON), (10.6, GLASS), (11.8, IRON), (13.8, GLASS)],
        )
        for y in range(-26, 20, 4):
            f.block(-49, y, 0.65, 0.36, 4.4, 14.6, STONE)
        f.block(-49, -5, 2, 41, 3.6, 4.15, IRON)
    else:
        # The glazed round return opposite the last stop. Orient the piers
        # on the mapped polygon instead of approximating it with a box.
        striped(f, poly, 10.9, WHITE, [(0.75, IRON), (9.95, GLASS)])
        for a, b in zip(poly.exterior.coords, list(poly.exterior.coords)[1:]):
            for p in np.linspace(a, b, math.ceil(math.dist(a, b) / 14), endpoint=False):
                u, v = (p - f.centre) @ f.matrix.T
                if u > -45 and v > -6:
                    f.block(u, v, 2.1, 2.3, -1, 11.2, WHITE)


NAMES = {
    1211532815: "bensinstasjon",
    937953531: "vaagsbygd",
    935717452: "rona",
    206772163: "oest",
    172136767: "stasjon",
    9520225: "lundsbroa",
    174673066: "campushall",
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
    special = {
        172136767: station,
        9520225: bridge_house,
        173829550: cathedral,
        109896210: town_hall,
        174803002: oddernes,
        938141355: terminal,
        273362400: kilden,
    }
    if osm in special:
        special[osm](f)
    elif osm in (1211532815, 937953531, 935717452, 206772163):
        retail(f, poly, osm)
    elif osm == 9407884:
        striped(f, poly, 14, WHITE, [(1.5, IRON), (4.7, GLASS), (8.3, WHITE), (9.6, GLASS)])
        # Recessed shopping galleries, mullions and broad white frames.
        for a, b in zip(poly.exterior.coords, list(poly.exterior.coords)[1:]):
            dist = math.dist(a, b)
            if dist < 9:
                continue
            for x, y in np.linspace(a, b, math.ceil(dist / 5), endpoint=False):
                u, v = (np.array([x, y]) - f.centre) @ f.matrix.T
                f.block(u, v, 0.38, 0.38, -1, 13, WHITE)
        # The west door is on the long oblique side. Attach the red portal
        # directly to that edge, leaving the pedestrian bridge unobstructed.
        for a, b in zip(poly.exterior.coords, list(poly.exterior.coords)[1:]):
            if math.dist(a, b) < 190:
                continue
            midpoint = np.array(a) * 0.48 + np.array(b) * 0.52
            u, v = (midpoint - f.centre) @ f.matrix.T
            if v > -80:
                continue
            door = Frame(mesh, poly, base)
            door.centre = midpoint
            axis = (np.array(b) - a) / math.dist(a, b)
            if axis[0] < 0:
                axis = -axis
            door.matrix = np.array([axis, [-axis[1], axis[0]]])
            door.block(0, 0, 14, 3, -2, 13, GLASS)
            for side in (-1, 1):
                door.block(7 * side, 0, 1.1, 4, -2, 14, BRICK)
            door.block(0, 0, 15, 4, 13, 14, BRICK)
            door.block(0, -2, 15, 4, 4.2, 4.7, IRON)
            door.block(0, -4.04, 14, 0.1, 4.2, 4.36, LIGHT)
    elif osm == 36911274:
        striped(f, poly, 13, WHITE, [(3, STONE), (5.7, GLASS), (8.4, WHITE), (11, GLASS)])
    elif osm in (295737839, 174673066):
        sports_halls(f, poly, osm == 295737839)
    else:
        top = {146806628: 17, 1542884974: 19, 303637962: 13}[osm]
        bands = []
        for h in range(3, top, 4):
            bands.extend([(h, BRICK), (h + 1.6, GLASS)])
        striped(f, poly, top, BRICK, bands)
        if osm == 146806628:
            campus(f)
