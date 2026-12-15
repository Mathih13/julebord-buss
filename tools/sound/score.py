"""Original score, 'Snø på taket'. Notes are MIDI pitches. Patterns use sixteenth notes."""

from functools import lru_cache

import numpy as np
from scipy.signal import fftconvolve

from .studio import RATE, TAU, band, fade, lay, noise, phase, pitch, save, time, unit

# Bass root followed by a four-note voicing, leaving space for the bass and tune.
CHORD = {
    "G": (31, 55, 59, 62, 66),
    "A": (33, 57, 61, 64, 66),
    "F": (30, 57, 61, 64, 66),
    "B": (35, 57, 59, 62, 66),
    "E": (28, 55, 59, 62, 64),
    "7": (33, 55, 57, 61, 64),
    "D": (38, 54, 57, 59, 62),
    "d": (38, 54, 57, 60, 62),
    "g": (31, 55, 58, 62, 64),
}
HOOK = [
    [(0, 71, 2), (3, 74, 2), (6, 78, 4), (12, 76, 2), (14, 74, 2)],
    [(0, 73, 5), (7, 69, 1), (8, 71, 2), (11, 73, 2)],
    [(0, 69, 2), (3, 73, 2), (6, 76, 4), (12, 74, 2), (14, 73, 2)],
    [(0, 71, 6), (10, 66, 2), (12, 69, 2), (14, 71, 2)],
    [(0, 74, 3), (4, 71, 2), (6, 67, 3), (10, 71, 2), (13, 74, 2)],
    [(0, 76, 4), (6, 73, 2), (8, 69, 2), (11, 73, 2), (14, 76, 2)],
    [(0, 78, 3), (4, 81, 2), (6, 78, 3), (10, 76, 2), (12, 74, 3)],
    [(2, 69, 2), (6, 72, 2), (10, 74, 4)],
]


@lru_cache(None)
def instrument(kind, note, length):
    rng = np.random.default_rng(203 + note)
    duration = length / 1000
    t = time(duration + 0.15)
    f = pitch(note)
    p = TAU * f * t
    env = np.exp(-np.maximum(0, t - duration) * 34) * fade(t, 0.004, 0.02)
    if kind == "bell":
        x = sum(
            a * np.sin(p * r) * np.exp(-d * t)
            for r, a, d in [(1, 1, 4.5), (2.006, 0.35, 6), (2.96, 0.22, 10), (4.18, 0.25, 17)]
        )
    elif kind == "keys":
        x = np.sin(p + (1.24 * np.exp(-10 * t) + 0.23) * np.sin(2 * p)) + 0.4 * np.sin(p * 1.004)
        x *= 0.6 * np.exp(-3 * t) + 0.4 * np.exp(-0.7 * t)
    elif kind == "bass":
        p -= 0.39 * np.exp(-52 * t)
        x = np.tanh(
            1.6
            * (
                np.sin(p)
                + 0.47 * np.sin(2 * p)
                + 0.31 * np.sin(3 * p)
                + np.exp(-14 * t) * (0.4 * np.sin(5 * p) + 0.22 * np.sin(8 * p))
            )
        )
        x *= np.exp(-1.8 * t)
    elif kind == "brass":
        p += 0.35 * np.exp(-60 * t) + 0.16 * np.sin(t * 34) * np.minimum(1, 4 * t)
        x = sum(
            (np.sin(p * h) + 0.52 * np.sin(p * h * 0.994) + 0.43 * np.sin(p * h * 1.005))
            * (1 + np.exp(-8 * t) * h * 0.14)
            / h**1.18
            for h in range(1, 9)
        )
        x *= fade(t, 0.024) * (0.7 + 0.35 * np.exp(-4 * t))
    elif kind == "pad":
        x = sum(np.sin(p * h * detune) / h**1.65 for h in range(1, 6) for detune in [0.995, 1.003])
        x *= fade(t, 0.19, 0.15)
    elif kind == "kick":
        x = np.sin(phase(48 + 115 * np.exp(-38 * t) + 330 * np.exp(-250 * t))) * np.exp(-8 * t)
        x = np.tanh(x * 1.65) + 0.27 * noise(rng, t, 1500, 6900) * np.exp(-120 * t)
        env = fade(t, 0.0005)
    elif kind == "snare":
        x = noise(rng, t, 1050, 11500) * np.exp(-14 * t) + 0.4 * np.sin(
            phase(181 + 120 * np.exp(-78 * t))
        ) * np.exp(-20 * t)
        for delay in [0.008, 0.015, 0.024]:
            x += 0.64 * noise(rng, t, 730, 4700) * np.exp(-27 * abs(t - delay))
    elif kind == "sleigh":
        x = sum(
            noise(rng, t, f - 90, f + 90) * np.sin(phase(400 + 80 * noise(rng, t, 5, 60)) + f)
            for f in [3300, 4215, 5750, 7850, 8670, 11670]
        )
        x *= np.exp(-19 * t) + 0.47 * np.exp(-29 * abs(t - 0.052))
    elif kind == "hat":
        x = noise(rng, t, 7100, 14200) * np.exp(-t / duration * 3.8)
    return unit(x * env).astype("f")


# The bridge starts on the relative minor. The G minor in the turnaround borrows a Bb.
BRIDGE = [
    [(2, 66, 2), (4, 71, 4), (9, 73, 2), (12, 74, 3)],
    [(0, 73, 2), (3, 69, 2), (6, 66, 7)],
    [(2, 67, 2), (4, 71, 4), (9, 74, 2), (12, 78, 3)],
    [(0, 76, 2), (3, 73, 2), (6, 69, 7)],
    [(0, 71, 2), (2, 74, 2), (4, 78, 6), (12, 76, 2), (14, 74, 2)],
    [(0, 73, 2), (2, 76, 2), (4, 81, 6), (12, 78, 2), (14, 76, 2)],
    [(0, 74, 5), (6, 70, 3), (10, 67, 4)],
    [(0, 69, 4), (6, 73, 3), (10, 76, 2), (13, 81, 2)],
]
# Each character selects an eight-bar orchestration. A is the main tune, B the bridge,
# K a keyboard variation, P a percussion/bass break, S a sparse snow-globe interlude.
FORM = {
    "menu": (118, "AKSBPK"),
    "drive": (132, "KAPBKSAKBPABSKBPAKBA"),
    "hurry": (150, "BAK"),
}


def produce(name):
    rng = np.random.default_rng(141)
    tempo, arrangement = FORM[name]
    dance = name != "menu"
    step = 15 / tempo
    length = round(len(arrangement) * 128 * step * RATE)
    main = np.zeros((length + RATE * 4, 2), dtype="f")
    room = np.zeros_like(main)
    for bar in range(len(arrangement) * 8):
        section, measure = divmod(bar, 8)
        part = arrangement[section]
        root, *notes = CHORD[("BFG7BFg7" if part == "B" else "GAFBE7Dd")[measure]]
        big = name == "hurry" or (name == "drive" and section >= 10)
        sparse = part == "S" and measure < 6

        def play(pos, kind, midi, dur, gain, pan=0.0, send=0.16, bar=bar):
            swing = 0.13 if not dance and pos % 2 == 1 else 0
            start = (16 * bar + pos + swing) * step
            clip = instrument(kind, midi, round(dur * step * 1000))
            lay(main, start, clip, gain, pan)
            lay(room, start, clip, gain * send, pan)

        if not sparse:
            kicks = [0, 4, 8, 12] if dance and part != "P" else [0, 6, 10]
            for pos in kicks:
                play(pos, "kick", 0, 4, 0.85 if dance else 0.65, send=0.025)
            for pos in [4, 12]:
                play(pos, "snare", bar % 3, 3, 0.65 if dance else 0.46, send=0.28)
            if measure == 7:
                for pos in [10, 13, 14, 15] if big else [11, 14, 15]:
                    play(pos, "snare", pos, 2, 0.24 + 0.06 * (pos - 10), 0.12 * (pos - 13))
            if big:
                for pos in [3, 7, 11, 15]:
                    play(pos, "hat", pos, 0.7, 0.115, -0.28)
        for pos in range(0, 16, 2):
            if not sparse:
                play(pos, "hat", bar % 2, 1.8 if pos % 4 else 0.55, 0.22 if pos % 4 else 0.13, 0.38)
            if part != "P" and (pos % 4 or part == "A"):
                play(pos, "sleigh", pos, 2, rng.uniform(0.12, 0.22), -0.42, 0.34)
        bass = [(0, 0, 2.7), (3, 12, 0.8), (6, 7, 1.6), (8, 0, 2.4), (11, 12, 1.3), (14, 7, 1.4)]
        if sparse:
            bass = [(0, 0, 8), (10, 7, 4)]
        elif part in "BP" or measure == 7:
            bass = [(0, 0, 4), (5, 7, 1), (7, 12, 2), (10, 7, 1.5), (12, 0, 1.7), (15, 12, 0.9)]
        for pos, interval, dur in bass:
            play(pos, "bass", root + interval, dur, 0.55 if interval == 0 else 0.41, send=0.014)
        for n, note in enumerate(notes):
            pan = -0.57 + 0.38 * n
            if part != "P":
                play(0, "pad", note, 16, 0.11 if sparse else 0.075, pan, 0.33)
            for pos in [2, 6, 10, 14] if dance else [0, 5, 9, 14]:
                if part != "P" or pos in [6, 9, 14]:
                    play(pos, "keys", note, 1.6 if dance else 3.2, 0.16, pan, 0.36)
        if part in "SP" or big:
            for pos, voice in enumerate([0, 2, 1, 3, 2, 3, 0, 1]):
                play(
                    2 * pos,
                    "bell" if sparse else "keys",
                    notes[voice] + 12,
                    4,
                    0.17 if part in "SP" else 0.079,
                    0.48 if pos % 2 else -0.48,
                    0.5,
                )
        if part in "ABK":
            for pos, note, dur in (BRIDGE if part == "B" else HOOK)[measure]:
                lead = "brass" if dance and part != "K" else "keys"
                play(pos, lead, note, dur * 0.86, 0.38, -0.08, 0.32)
                if part != "B" or measure >= 4:
                    play(pos, "bell", note + 12, 5, 0.107 if dance else 0.16, 0.29, 0.37)
                if big and part == "A":
                    play(pos, "brass", note - 12, dur * 0.72, 0.14, 0.37, 0.28)
        if name == "hurry":
            for pos in [0, 4, 8, 12]:
                play(pos, "bell", 93 if pos == 0 else 88, 0.45, 0.12, -0.52)
    finish(name, main, room, length, rng)


def finish(name, main, room, length, rng):
    # Fold echoes and sustaining notes over the downbeat. The room has diffuse stereo tails.
    for ch in range(2):
        t = time(1.6)
        ir = band(rng.normal(size=t.size), 300, 6700) * np.exp(-4.4 * t) * (t > 0.027)
        main[:, ch] += fftconvolve(room[:, ch], (ir / np.linalg.norm(ir)).astype("f"))[: len(main)]
        delay = round(45 / FORM[name][0] * RATE)
        main[delay:, ch] += 0.43 * room[:-delay, 1 - ch]
    main[: len(main) - length] += main[length:]
    save(name + ".ogg", np.tanh(main[:length] * 0.78), peak=0.74)


def sting(record):
    x = np.zeros((RATE * 4, 2))
    for i, note in enumerate([62, 66, 69, 74, 78, 81, 86] if record else [69, 66, 62]):
        at = i * (0.115 if record else 0.19)
        lay(x, at, instrument("brass", note, 220), 0.45, (-1) ** i * 0.28)
        lay(x, at, instrument("bell", note + 12, 680), 0.27)
        lay(x, at, instrument("snare", i, 280), 0.23)
    for n, note in enumerate([38, 57, 62, 66, 71, 76]):
        lay(x, at + 0.21, instrument("keys" if n else "bass", note, 1320), 0.4, n * 0.18 - 0.45)
        if record:
            lay(x, at + 0.32 + n * 0.11, instrument("bell", note + 12, 1170), 0.23, 0.5 - n * 0.2)
    save("record.ogg" if record else "result.ogg", np.tanh(x[: int(RATE * (3.1 if record else 2.1))]))


def build():
    for track in FORM:
        produce(track)
    for record in (True, False):
        sting(record)
