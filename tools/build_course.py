"""Place the M1 encounters on the latest route. Run python tools/build_course.py."""
from collections import Counter
from itertools import accumulate
import json
from math import atan2, copysign, degrees, dist, remainder, tau
from pathlib import Path

DATA = Path(__file__).resolve().parents[1] / "game/data"


def build(route):
    # Map chainage is sampled every 10 m. Godot bakes the straight chords
    # between these control points, which cut across some sharp city bends.
    path = [(x, y + .1, z) for (x, z), y in zip(route["path"], route["heights"])]
    along = list(accumulate((dist(a, b) for a, b in zip(path, path[1:])), initial=0))
    stops = {s["name"]: s["along_m"] for s in route["stops"]}
    tunnels = route["tunnels"]
    items = []

    def bearing(a, b):
        return atan2(path[b][2] - path[a][2], path[b][0] - path[a][0])

    def bend(i):
        return degrees(remainder(bearing(i, i + 2) - bearing(i - 2, i), tau))

    def grade(i):
        return abs(path[i + 1][1] - path[i - 1][1]) / 20

    def add(m, lane, kind):
        i = round(m / 10)
        assert min(abs(i * 10 - s) for s in stops.values()) >= 72, (m, kind)
        items.append([round(along[i], 2), lane, kind])

    def corner(m, kind="clock", reach=1.45):
        # The inside of a turn rewards cutting the apex or holding a drift.
        i = max(range(m // 10 - 4, m // 10 + 5), key=lambda j: abs(bend(j)))
        add(i * 10, copysign(reach, bend(i)), kind)

    def straight(m, lane, jump=False, *, before=None):
        # Prefer a level takeoff and landing, or a full boost with no hard
        # turn or braking zone. Never launch inside a tunnel or at a portal.
        candidates = []
        for i in range(m // 10 - 5, m // 10 + 6):
            end = i + (9 if jump else 28)
            if items and along[i] - items[-1][0] < 86:
                continue
            if before and along[round(before / 10)] - along[i + (2 if jump else 0)] < 86:
                continue
            if any(i * 10 - 75 < s < end * 10 + 45 for s in stops.values()):
                continue
            if jump and any(i * 10 - 40 < b and end * 10 + 40 > a for a, b in [*tunnels, (2880, 2890)]):
                continue
            turns = max(abs(bend(j)) for j in range(i - 2, end))
            slope = max(grade(j) for j in range(i, end))
            if turns < (10 if jump else 19):
                candidates.append((turns + slope * (160 if jump else 35) + abs(i * 10 - m) * .14, i))
        assert candidates, m
        i = min(candidates)[1]
        if jump:
            add(i * 10, lane, "ramp")
            add(i * 10 + 20, lane, "air_clock")
        else:
            add(i * 10, lane, "coffee")
        return i * 10

    def approach(name, kind, lane):
        # Take the power before the braking zone. For short links keep the
        # middle clear so a driver can set up the next stop.
        add(stops[name] - 122, lane, kind)

    def fork(m, left, right):
        add(m, -2.5, left)
        add(m, 2.5, right)

    # Vågsbygd. Teach time, then tickets and boarding well before any penalty.
    add(110, 1.0, "clock")
    approach("Lumberkrysset", "double", -1.15)
    add(550, 1.35, "pass")
    approach("Trekanten", "express", -1.3)
    # First tunnel. Coffee gives a straight run through the parked car.
    straight(tunnels[0][0] + 95, -1.25)
    add(1110, -1.25, "car")
    fork(1280, "clock", "pass")
    add(1470, 2.85, "snow")
    corner(1720)
    corner(1990, "pass")
    approach("Kolsdalen", "express", 1.25)

    # The long link to the centre. A blind summit, then a runway.
    add(2370, -2.2, "luggage")
    corner(2520, reach=2.25)
    straight(2670, 1.2)
    straight(2940, 1.2, True, before=3080)  # Beyond the footbridge at 2886 m on Vesterveien.
    add(3080, -2.4, "sled")
    corner(3250, reach=2.25)
    add(3420, 1.1, "pass")
    corner(3570)
    straight(3760, -1.6, True, before=3900)
    add(3900, 2.25, "cone")
    corner(4020)
    # Narrow city grid. Luggage and nisser yield to a clear inside line.
    add(4390, -2.2, "nisse")
    corner(4530, reach=2.25)
    approach("Rådhuset", "express", 1.55)
    fork(4990, "pass", "clock")
    approach("Kvadraturen videregående skole", "double", 2.25)
    corner(5340)
    straight(5470, 2.25, True)
    approach("Lund Torv", "double", -2.15)
    approach("Østerveien", "express", 1.2)
    add(6290, 2.1, "luggage")
    add(6460, -1.3, "clock")
    add(6790, -2.5, "sled")
    add(6990, 1.1, "pass")

    # Universitetet to Vige. Follow the tunnel arc. The next flat stretch
    # gives a choice of time or a clean approach to a full stop.
    corner(tunnels[1][0] + 135)
    add(tunnels[1][1] - 155, -2.2, "car")
    approach("Prestebekken", "express", 1.35)
    corner(8310, reach=2.25)
    add(8520, 2.35, "nisse")
    fork(stops["Bjørndalssletta"] - 145, "clock", "double")
    add(9030, 2.2, "clock")
    add(9190, -2.35, "cone")
    approach("Vollevannet", "double", 2.3)
    add(9660, 1.1, "clock")
    approach("Vige", "express", -1.85)

    # Varoddbrua. Find the long uphill deck and crest between Vige and
    # the next tunnel. Two boosted rams, then launch into the skyline.
    deck = range(round(stops["Vige"] / 10) + 53, tunnels[2][0] // 10 - 15)
    crest = max(list(deck)[-18:], key=lambda j: path[j][1]) * 10
    bridge = max(list(deck)[:10], key=grade) * 10
    add(10070, -1.35, "clock")
    coffee = straight(bridge - 130, 1.4)
    add(coffee + 100, 1.4, "car")
    add(coffee + 190, 1.4, "car")
    add(coffee + 340, -2.25, "clock")
    straight(crest, -2.4, True)
    # A string of chances to stay alive in the last minute. Alternate a
    # forgiving line with a temptation in the traffic lane.
    straight(tunnels[2][0] + 75, 1.25)
    add(11470, 1.25, "clock")
    fork(11660, "clock", "pass")
    add(11850, -2.4, "sled")
    add(12030, 1.25, "clock")
    approach("Strømsdalen", "express", 1.85)
    corner(12770)
    corner(13110, "pass")
    straight(13370, -1.35, before=13510)
    add(13510, -1.35, "luggage")
    add(13620, -1.35, "clock")
    straight(13940, 2.35, True, before=stops["Timeneskrysset"] - 122)
    approach("Timeneskrysset", "double", 2.25)
    corner(14420, reach=2.25)
    add(14600, 2.35, "nisse")
    approach("Barstølveien nedre", "double", -1.25)
    corner(15120, reach=2.25)
    straight(15250, 1.2)
    add(15420, 1.2, "clock")
    approach("Skibåsen", "express", -1.4)
    approach("Sørlandstunet", "double", 1.25)
    approach("Sørlandssenteret vest", "express", -1.25)
    corner(16410)

    items.sort()
    for a, b in zip(items, items[1:]):
        if b[0] == a[0]:
            assert b[1] - a[1] >= 5
        elif b[2] != "air_clock":
            assert b[0] - a[0] >= 85, (a, b)
    return items


if __name__ == "__main__":
    entries = build(json.loads((DATA / "route.json").read_text()))
    (DATA / "course.json").write_text("[\n" + ",\n".join("  " + json.dumps(row) for row in entries) + "\n]\n")
    print(Counter(row[2] for row in entries))
