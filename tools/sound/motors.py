"""Three engines recorded at fixed revs. Game mixes exhaust and intake under load."""

import numpy as np

from .studio import TAU, band, fade, noise, phase, save, time, unit, wrap


def motor(index):
    rng = np.random.default_rng(451 + index)
    cylinders, rpm, pipes, horn = [
        (6, 1210, [117, 252, 531], [311, 392]),
        (4, 2010, [175, 372, 674], [440, 554]),
        (6, 980, [103, 217, 422], [185, 233, 277]),
    ][index]
    t = time(2.55)
    # Four-stroke firing order. Small imbalances let the individual cylinders come through.
    cycles = phase(rpm / 120 * (1 + 0.009 * np.sin(18 * t) + 0.004 * noise(rng, t, 3, 20))) / TAU
    fired = cycles * cylinders
    age = fired % 1
    force = rng.uniform(0.72, 1.2, cylinders)[fired.astype(int) % cylinders]
    pulse = force * np.exp(-age * 6) * (1 + noise(rng, t, 100, 2800) * 0.38)
    exhaust = band(pulse, 32, 170)
    manifold = sum(band(pulse, f * 0.82, f * 1.2) for f in pipes)
    clatter = np.exp(-age * 14) * noise(rng, t, 680, 3900)
    idle = 0.9 * unit(exhaust) + 0.38 * unit(manifold) + 0.31 * clatter + 0.09 * noise(rng, t, 50, 600)
    intake = noise(rng, t, 150, 1150) * (0.52 + 0.42 * np.cos(TAU * fired))
    load = unit(manifold) + 0.72 * intake + 0.23 * clatter + 0.066 * np.sin(TAU * cycles * 41)
    save(f"motor{index}.wav", wrap(np.tanh(idle * 1.45)))
    save(f"load{index}.wav", wrap(np.tanh(load * 1.7)))
    t = time(0.76)
    chord = np.zeros_like(t)
    for n, f in enumerate(horn):
        start = n * 0.012
        local = np.maximum(0, t - start)
        p = phase(
            f * (1 - 0.083 * np.exp(-local * 38) + 0.003 * np.sin(53 * t) - 0.13 * np.maximum(0, t - 0.52))
        )
        reed = sum(np.sin(h * p + 0.34 * h) / (h**0.78) for h in range(1, 10))
        chord += reed * fade(local, 0.025, 0.18)
    x = np.tanh(chord * 0.64) + noise(rng, t, 300, 3600) * 0.11 * fade(t, 0.006, 0.16)
    save(f"horn{index}.wav", x + 0.16 * np.roll(x, 1780) * fade(t, 0.12, 0.09))
