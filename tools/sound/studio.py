"""Offline sound design helpers. Signals are mono or frames × 2, in floating point."""

import subprocess
from pathlib import Path

import numpy as np
from scipy import signal
from scipy.io import wavfile

RATE = 32000
TAU = 2 * np.pi
OUT = Path(__file__).resolve().parents[2] / "game/assets/sounds"


def time(seconds):
    return np.arange(round(seconds * RATE)) / RATE


def pitch(note):
    return 440 * 2 ** ((note - 69) / 12)


def unit(x):
    return x / max(np.max(np.abs(x)), 1e-8)


def band(x, low, high):
    return signal.sosfilt(signal.butter(2, [low, high], "band", fs=RATE, output="sos"), x, axis=0)


def noise(rng, t, low, high):
    return unit(band(rng.normal(size=t.size), low, high))


def fade(t, attack=0.003, release=0.025):
    return np.clip(t / attack, 0, 1) * np.clip((t[-1] - t) / release, 0, 1)


def phase(hz):
    return np.cumsum(hz) * (TAU / RATE)


def wrap(x, seconds=0.25):
    """Overlap the extra tail with the head, leaving adjacent samples at the seam."""
    n = round(seconds * RATE)
    a = np.linspace(0, np.pi / 2, n)
    x[:n] = x[:n] * np.sin(a) + x[-n:] * np.cos(a)
    return x[:-n]


def lay(track, start, clip, gain=1.0, pan=0.0):
    offset = round(RATE * start)
    if track.ndim == 2 and clip.ndim == 1:
        clip = clip[:, None] * np.sqrt([1 - pan, 1 + pan])
    track[offset : offset + len(clip)] += clip[: len(track) - offset] * gain


def save(name, x, peak=0.85, rate=RATE):
    path = OUT / name
    path.parent.mkdir(parents=True, exist_ok=True)
    x = unit(x) * peak
    if path.suffix == ".wav":
        wavfile.write(path, rate, np.round(x * 32767).astype("<i2"))
    else:
        subprocess.run(
            [
                "ffmpeg",
                "-v",
                "error",
                "-y",
                "-f",
                "f32le",
                "-ar",
                str(rate),
                "-ac",
                str(x.shape[1] if x.ndim == 2 else 1),
                "-i",
                "-",
                "-fflags",
                "+bitexact",
                "-flags:a",
                "+bitexact",
                "-c:a",
                "libvorbis",
                "-q:a",
                "4",
                str(path),
            ],
            input=x.astype("<f4").tobytes(),
            check=True,
        )
