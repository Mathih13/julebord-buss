#!/usr/bin/env python3
"""Synthesizes the game's sound effects and music into game/assets/sounds. Stdlib only, fixed seed.
Jingle Bells (James Lord Pierpont, 1857) is in the public domain."""
import math, os, random, struct, wave

RATE = 22050
OUT = "game/assets/sounds"
random.seed(10)


def write(name, samples):
    peak = max(abs(s) for s in samples) or 1.0
    with wave.open(f"{OUT}/{name}.wav", "wb") as w:
        w.setnchannels(1); w.setsampwidth(2); w.setframerate(RATE)
        w.writeframes(b"".join(struct.pack("<h", int(s / peak * 0.9 * 32767)) for s in samples))
    print(f"{name}: {len(samples) / RATE:.2f} s")


def tone(freq, seconds, shape=lambda p: math.sin(2 * math.pi * p), decay=0.0, attack=0.004):
    n = int(seconds * RATE)
    return [shape(freq * i / RATE) * min(1.0, i / (attack * RATE)) * math.exp(-decay * i / RATE) * min(1.0, (n - i) / 200) for i in range(n)]


def mix(*tracks):
    out = [0.0] * max(len(t) for t in tracks)
    for t in tracks:
        for i, s in enumerate(t):
            out[i] += s
    return out


def noise(seconds, decay, smooth=0.0):
    out, last = [], 0.0
    for i in range(int(seconds * RATE)):
        last = last * smooth + random.uniform(-1, 1) * (1 - smooth)
        out.append(last * math.exp(-decay * i / RATE))
    return out


square = lambda p: 1.0 if p % 1.0 < 0.5 else -1.0
triangle = lambda p: 4 * abs(p % 1.0 - 0.5) - 1


def engine():
    # Whole cycles only, so the loop has no click. 55 Hz at pitch 1.0; the game raises the pitch with speed.
    base = 55
    n = RATE  # 1 s holds exactly 55 cycles.
    return [sum(math.sin(2 * math.pi * base * h * i / RATE) / h for h in (1, 2, 3, 5))
            + 0.35 * math.sin(2 * math.pi * 7 * i / RATE) * math.sin(2 * math.pi * base * 4 * i / RATE) for i in range(n)]


def music():
    # Notes as (semitones from A4, beats). Verse and chorus of Jingle Bells, chiptune style.
    E, G, C, D, F, A = -5, -2, -9, -7, -4, 0
    melody = [(E, 1), (E, 1), (E, 2), (E, 1), (E, 1), (E, 2), (E, 1), (G, 1), (C, 1.5), (D, .5), (E, 4),
              (F, 1), (F, 1), (F, 1.5), (F, .5), (F, 1), (E, 1), (E, 1), (E, .5), (E, .5),
              (E, 1), (D, 1), (D, 1), (E, 1), (D, 2), (G, 2),
              (E, 1), (E, 1), (E, 2), (E, 1), (E, 1), (E, 2), (E, 1), (G, 1), (C, 1.5), (D, .5), (E, 4),
              (F, 1), (F, 1), (F, 1.5), (F, .5), (F, 1), (E, 1), (E, 1), (E, .5), (E, .5),
              (G, 1), (G, 1), (F, 1), (D, 1), (C, 4)]
    beat = 60 / 170
    lead, bass = [], []
    for note, beats in melody:
        lead += tone(440 * 2 ** (note / 12), beats * beat, square, decay=3.0)
    roots = [C - 12, C - 12, F - 12, G - 12]
    beats_total = sum(b for _, b in melody)
    for i in range(int(beats_total)):
        bass += tone(440 * 2 ** ((roots[(i // 8) % 4]) / 12) / 2, beat, triangle, decay=4.0)
    return mix([s * 0.5 for s in lead], bass)


os.makedirs(OUT, exist_ok=True)
write("engine", engine())
write("bell", mix(tone(1320, 0.5, decay=7), tone(1760, 0.5, decay=9)))
write("crash", mix(noise(0.55, 8), noise(0.55, 5, 0.9), tone(70, 0.4, decay=10)))
write("cone", mix(noise(0.14, 30), tone(520, 0.14, triangle, decay=30)))
write("nisse", tone(190, 0.22, triangle, decay=6) + tone(170, 0.32, triangle, decay=6))
write("powerup", sum((tone(f, 0.08, square, decay=8) for f in (523, 659, 784, 1047)), []))
write("beep", tone(880, 0.12, square, decay=10))
write("go", tone(1320, 0.45, square, decay=5))
write("horn", mix(tone(233, 0.9, square), tone(294, 0.9, square), tone(349, 0.9, square)))
write("music", music())
