#!/usr/bin/env python3
"""Generates the sounds of the rest notification for both apps.

The sounds are computed here and use no recordings, so they are under the license of the
project. The result is the same on every run.
"""

import math
import struct
import wave
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
TARGETS = [ROOT / "App/Resources/Sounds", ROOT / "Android/app/src/main/res/raw"]
RATE = 44_100
PEAK = 0.89
ATTACK = 0.003
RELEASE = 0.03


def strike(frequency, partials, seconds):
    """A struck body: partials of (ratio, level, decay time) that fade at their own speed."""

    def sample(t):
        return sum(
            level * math.exp(-t / decay) * math.sin(2 * math.pi * frequency * ratio * t)
            for ratio, level, decay in partials
        )

    return seconds, sample


BELL = strike(1046.5, ((1, 1.0, 0.55), (2.76, 0.55, 0.28), (5.4, 0.25, 0.12)), 1.5)
GONG = strike(
    294.0,
    (
        (1, 0.8, 1.0),
        (1.51, 0.7, 0.8),
        (2.02, 0.9, 0.7),
        (2.74, 0.6, 0.5),
        (3.63, 0.5, 0.35),
        (5.21, 0.35, 0.18),
    ),
    2.6,
)

# Name: (start in seconds, tone) of every tone.
SOUNDS = {
    "rest_bell": [(0.0, BELL), (0.28, BELL)],
    "rest_gong": [(0.0, GONG)],
}


def render(tones):
    total = max(start + seconds for start, (seconds, _) in tones)
    samples = [0.0] * int(total * RATE)
    for start, (seconds, sample) in tones:
        offset = int(start * RATE)
        for i in range(min(int(seconds * RATE), len(samples) - offset)):
            t = i / RATE
            # Without soft edges a tone starts and ends with a click.
            edge = min(1.0, t / ATTACK, (seconds - t) / RELEASE)
            samples[offset + i] += edge * sample(t)
    scale = PEAK * 32_767 / max(abs(value) for value in samples)
    return struct.pack(f"<{len(samples)}h", *(round(value * scale) for value in samples))


def main():
    for name, tones in SOUNDS.items():
        data = render(tones)
        for target in TARGETS:
            target.mkdir(parents=True, exist_ok=True)
            with wave.open(str(target / f"{name}.wav"), "wb") as file:
                file.setnchannels(1)
                file.setsampwidth(2)
                file.setframerate(RATE)
                file.writeframes(data)


if __name__ == "__main__":
    main()
