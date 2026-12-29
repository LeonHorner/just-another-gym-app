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
LOUD = 0.89
QUIET = 0.4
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


def beep(frequency, seconds):
    """A steady tone with two overtones, so that it stands out from noise."""

    def sample(t):
        return sum(
            level * math.sin(2 * math.pi * frequency * ratio * t)
            for ratio, level in ((1, 1.0), (2, 0.35), (3, 0.2))
        )

    return seconds, sample


def whistle(seconds):
    """A referee whistle: a high tone that the ball inside makes flutter."""

    def sample(t):
        flutter = math.sin(2 * math.pi * 38 * t)
        phase = 2 * math.pi * 2_850 * t + 1.6 * flutter
        level = 0.72 + 0.28 * flutter
        return level * (math.sin(phase) + 0.3 * math.sin(2 * math.pi * 3_020 * t + flutter))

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
RING_BELL = strike(
    760.0,
    ((1, 0.7, 0.5), (1.19, 0.6, 0.45), (2.0, 0.9, 0.35), (2.74, 0.7, 0.25), (4.1, 0.5, 0.12)),
    1.4,
)


def soft(frequency):
    return strike(frequency, ((1, 1.0, 0.45), (2, 0.12, 0.2)), 1.3)


# Name: loudness and (start in seconds, tone) of every tone.
SOUNDS = {
    "rest_bell": (LOUD, [(0.0, BELL), (0.28, BELL)]),
    "rest_gong": (LOUD, [(0.0, GONG)]),
    "rest_boxing": (LOUD, [(0.0, RING_BELL), (0.22, RING_BELL), (0.44, RING_BELL)]),
    "rest_whistle": (LOUD, [(0.0, whistle(0.18)), (0.28, whistle(0.65))]),
    "rest_countdown": (
        LOUD,
        [(0.0, beep(880.0, 0.14)), (0.5, beep(880.0, 0.14)), (1.0, beep(1760.0, 0.6))],
    ),
    "rest_soft": (QUIET, [(0.0, soft(523.25)), (0.32, soft(783.99))]),
}


def render(peak, tones):
    total = max(start + seconds for start, (seconds, _) in tones)
    samples = [0.0] * int(total * RATE)
    for start, (seconds, sample) in tones:
        offset = int(start * RATE)
        for i in range(min(int(seconds * RATE), len(samples) - offset)):
            t = i / RATE
            # Without soft edges a tone starts and ends with a click.
            edge = min(1.0, t / ATTACK, (seconds - t) / RELEASE)
            samples[offset + i] += edge * sample(t)
    scale = peak * 32_767 / max(abs(value) for value in samples)
    return struct.pack(f"<{len(samples)}h", *(round(value * scale) for value in samples))


def main():
    for name, (peak, tones) in SOUNDS.items():
        data = render(peak, tones)
        for target in TARGETS:
            target.mkdir(parents=True, exist_ok=True)
            with wave.open(str(target / f"{name}.wav"), "wb") as file:
                file.setnchannels(1)
                file.setsampwidth(2)
                file.setframerate(RATE)
                file.writeframes(data)


if __name__ == "__main__":
    main()
