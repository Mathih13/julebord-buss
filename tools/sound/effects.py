"""Offline foley, feedback motifs and winter soundscape."""

import numpy as np

from .score import instrument
from .studio import TAU, band, fade, lay, noise, phase, save, time, wrap


def cues():
    # Pitch is meaningful on these cues. No random pitch at playback.
    for name, notes, interval, length in [
        ("move", [81], 0.04, 0.055),
        ("confirm", [74, 81], 0.076, 0.19),
        ("back", [76, 69], 0.079, 0.14),
        ("recover", [69, 74, 78], 0.09, 0.25),
        ("beep", [74], 0.1, 0.14),
        ("go", [74, 81, 86], 0.055, 0.44),
        ("clock", [88, 81, 88, 93], 0.095, 0.18),
        ("double", [74, 78, 81, 86, 90], 0.06, 0.27),
        ("bell", [81, 86], 0.135, 0.67),
        ("coin", [86], 0.06, 0.095),
        ("perfect", [78, 81, 86, 93], 0.06, 0.42),
        ("chain", [81, 85, 88, 90, 93], 0.06, 0.25),
        ("blue", [74, 81], 0.045, 0.26),
        ("orange", [78, 81, 86], 0.043, 0.33),
        ("pink", [81, 86, 90, 93], 0.04, 0.4),
        ("streak", [74, 78, 81, 86], 0.09, 0.41),
    ]:
        x = time(interval * len(notes) + length + 0.15) * 0
        for i, note in enumerate(notes):
            lay(x, i * interval, instrument("bell", note, round(length * 1000)), 0.73)
            lay(x, i * interval, instrument("keys", note - 12, round(length * 670)), 0.55)
        save(name + ".wav", x)


def hits(rng):
    def knock(freq, decay, grit):
        t = time(0.55)
        p = phase(freq * (1 + 1.2 * np.exp(-40 * t)))
        x = (np.sin(p) + 0.54 * np.sin(1.76 * p) + 0.34 * np.sin(3.81 * p)) * np.exp(-t * decay)
        x += noise(rng, t, 130, 3300) * grit * np.exp(-t * 25)
        return x * fade(t, 0.0007)

    t = time(1.2)
    for name, fundamental, pieces in [("crash", 62, 33), ("cone", 298, 2), ("land", 72, 7), ("ram", 91, 16)]:
        x = noise(rng, t, 65, 670) * np.exp(-8 * t) * 1.75
        lay(x, 0, knock(fundamental, 12, 1.7))
        lay(x, 0.058 if name == "crash" else 0.125, knock(fundamental * 1.47, 16, 2), 0.6)
        for _ in range(pieces):
            at = rng.uniform(0.04, 0.68)
            f = rng.uniform(404, 2330) if name != "land" else rng.uniform(90, 320)
            lay(x, at, knock(f, 20, 0.65), 0.54 * np.exp(-3 * at))
        if name in ("ram", "crash"):
            x += noise(rng, t, 2300, 9500) * np.exp(-6 * t) * 1.45
        save(name + ".wav", np.tanh(x) * fade(t, 0.001))
    # Descending and wobbling as the car spins away.
    p = phase(196 + 685 * np.exp(-2 * t) + 38 * np.sin(28 * t))
    save("flyby.wav", (np.sin(p) + 0.47 * np.sin(2 * p)) * fade(t, 0.084, 0.42) * np.exp(-1.3 * t))
    x = np.zeros_like(t)
    for n in range(3):
        lay(x, 0.14 * n, instrument("sleigh", n, 340))
        lay(x, 0.14 * n, knock(185 - n * 27, 14, 0.36), 0.5)
    save("nisse.wav", x)
    save(
        "brake.wav",
        (noise(rng, t, 830, 5600) + 0.6 * noise(rng, t, 3250, 3540)) * fade(t, 0.02) * np.exp(-5 * t),
    )
    x = noise(rng, t, 710, 3800) * np.exp(-5 * t) * fade(t, 0.025)
    x += noise(rng, t, 180, 700) * np.exp(-9 * np.abs(t - 0.32))
    x += np.sin(phase(310 + 190 * np.sin(6 * t))) * np.exp(-9 * np.abs(t - 0.24)) * 0.24
    for at in [0.0, 0.46, 0.53]:
        lay(x, at, knock(117, 24, 1.2), 0.44)
    save("door.wav", x * fade(t))
    for name, f1, f2 in [("boost", 104, 423), ("ramp", 207, 815), ("coffee", 326, 1220)]:
        p = phase(f1 + (f2 - f1) * (1 - np.exp(-3.4 * t)))
        x = (0.31 * np.sin(p) + 0.2 * np.sin(2.01 * p) + 0.13 * np.sin(3 * p)) * np.exp(-2.9 * t)
        x += noise(rng, t, 135, 1800) * np.exp(-6 * np.abs(t - 0.2)) * 1.4
        if name == "coffee":
            for at in np.arange(0, 0.6, 0.055):
                lay(x, at, knock(375 + at * 1090, 35, 0.11), 0.43)
        else:
            lay(x, 0, knock(68, 9, 0.8), 0.72)
        save(name + ".wav", x * fade(t))
    x = noise(rng, t, 90, 1700) * np.exp(-5 * t)
    for _ in range(140):
        at = rng.uniform(0.005, 0.61)
        lay(x, at, knock(rng.uniform(320, 770), 132, 0.05), 0.12 * np.exp(-4 * at))
    save("bank.wav", x * fade(t))


def loops(rng):
    t = time(2.25)

    def air(a, b):
        return noise(rng, t, a, b)

    # Road texture, grains of packed snow, resonant tyre slip, scraping panels.
    save("road.wav", wrap(air(87, 410) + 0.52 * air(730, 2500)))
    grains = air(130, 1500) * (0.23 + np.abs(air(2, 85)))
    save("snow.wav", wrap(grains + 0.4 * air(2600, 5100) * air(7, 44)))
    scrape = air(100, 900) + air(1330, 3260) * (0.35 + air(3, 28))
    save("scrape.wav", wrap(scrape))
    skid = air(480, 2200)
    for f in (540, 788, 1065):
        skid += (air(2, 13) + 0.35) * 0.52 * np.sin(phase(f * (1 + air(2, 51) * 0.14)))
    save("tyre.wav", wrap(skid))
    charge = np.sin(TAU * 293.66 * t) + 0.52 * np.sin(TAU * 441 * t) + 0.3 * np.sin(TAU * 884 * t)
    save("charge.wav", wrap(charge * (0.6 + 0.24 * np.sin(47 * t)) + 0.54 * air(1850, 4900)))
    save(
        "jet.wav", wrap(air(235, 780) + 0.83 * air(1100, 3900) + 0.09 * np.sin(phase(813 + air(1, 15) * 67)))
    )
    save(
        "traffic.wav",
        wrap(air(121, 750) + 0.62 * air(1210, 4200) + 0.23 * np.sin(phase(107 + air(1, 10) * 4))),
    )
    t = time(8.25)
    wind = air(110, 670) + air(739, 1650) * 0.34
    save("wind.ogg", wrap(wind * (0.72 + 0.31 * air(0.3, 1.5))))
    # Water against the quay, distant ship's chord, downtown road wash.
    t = time(29.25)
    city = air(74, 370) * 0.44 + air(420, 1440) * 0.12
    city += (0.68 + 0.34 * np.sin(t * 1.82) + 0.16 * air(0.4, 2.7)) * air(470, 4500) * 0.23
    for start, end in [(6, 7.65), (8.29, 9.15)]:
        env = np.interp(t, [start, start + 0.22, end, end + 0.79], [0, 1, 1, 0])
        city += env * sum(0.042 * np.sin(TAU * f * t) for f in [117, 175, 234.2, 349])
    save("city.ogg", wrap(city))
    # An animated crowd without intelligible background words.
    for cheering in (True, False):
        t = time(1.42 if cheering else 3.25)
        voices = np.zeros_like(t)
        for i in range(26):
            f0 = rng.uniform(122, 300) * (1.65 if cheering else 1.0)
            contour = (1 + 0.14 * air(1, 5)) * (1.23 - 0.32 * t if cheering else 1.0)
            p = phase(f0 * contour)
            v = sum(np.sin(p * h) / h for h in range(1, 9))
            v = band(v, 500, 900) + band(v, 1150, 1960) * 0.67
            voices += v * np.maximum(0, air(1, 6) + 0.25)
        voices += air(600, 4000) * 1.3
        if cheering:
            save("cheer.wav", voices * fade(t, 0.13, 0.87))
        else:
            save("crowd.ogg", wrap(voices))


def course():
    # Ticket reader, folding doors, a tumbling tower and sleigh runners.
    rng = np.random.default_rng(210)
    t = time(.85)
    for name, notes in [("pass", [78, 85, 90]), ("express", [86, 86, 93]), ("warning", [74, 69])]:
        x = t * 0
        for i, note in enumerate(notes):
            lay(x, .10 * i, instrument("bell", note, 270))
            lay(x, .10 * i, instrument("keys", note - 12, 190), .6)
        if name == "express":
            x += noise(rng, t, 1200, 6500) * np.exp(-9 * np.abs(t - .28)) * .46
        save(name + ".wav", x)
    x = t * 0
    for i in range(4):
        thud = np.sin(phase((240 - 39 * i) * (1 + np.exp(-21 * t))))
        lay(x, i * .12, (thud + noise(rng, t, 250, 2100)) * np.exp(-20 * t) * fade(t))
    save("luggage.wav", x)
    x = noise(rng, t, 900, 5200) * np.exp(-5 * t)
    for i in range(5):
        lay(x, .09 * i, instrument("sleigh", i, 340))
    save("sled.wav", x * fade(t))


def build():
    course()
    rng = np.random.default_rng(1729)
    cues()
    hits(rng)
    loops(rng)
