#!/usr/bin/env -S uv run --script
# /// script
# requires-python = ">=3.12,<3.13"
# dependencies = ["numpy==2.5.5", "scipy==1.18.1", "piper-tts==1.9.1", "onnxruntime==1.32.0"]
# ///
"""Bake Siste Buss audio. Run from the repo root with FFmpeg (libvorbis) on PATH."""

import argparse
from pathlib import Path

from sound import effects, motors, score, voices


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--only", choices=["music", "effects", "voices"])
    parser.add_argument("--cache", type=Path, default=Path.home() / ".cache/siste-buss")
    args = parser.parse_args()
    if args.only in (None, "music"):
        score.build()
    if args.only in (None, "effects"):
        for index in range(3):
            motors.motor(index)
        effects.build()
    if args.only in (None, "voices"):
        voices.build(args.cache)


if __name__ == "__main__":
    main()
