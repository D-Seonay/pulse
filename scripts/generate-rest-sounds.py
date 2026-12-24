#!/usr/bin/env python3
"""Generates the sounds of Pulse's session (#186) in Pulse/Sounds, at the root of the app bundle:

- pulse-rest-end.caf: two rising bell notes (A5 then E6), 1.4 s. The session screen plays it at the end of the rest, and
  the end-of-rest notification reuses it (`UNNotificationSound(named:)`, a file under 30 s in the app bundle).
- pulse-rest-tick.caf: a brief tick (70 ms), for each of the last three seconds with « Bips 3-2-1 ».
- pulse-record.caf: three bell notes rising quickly (C6, E6, G6) and a shimmering C7, 0.9 s. The session screen plays
  it when a set that beats a record is validated (« Son des records »).

Additive synthesis with no dependency (standard library), 16-bit mono PCM at 44.1 kHz, then
`afconvert -f caff -d LEI16` (macOS). The result is deterministic: running the script again gives the same files.

Usage: scripts/generate-rest-sounds.py
"""
import math
import os
import struct
import subprocess
import sys
import tempfile
import wave

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUTPUT = os.path.join(ROOT, "Pulse", "Sounds")
RATE = 44_100

# The partials of a small soft bell: (ratio to the fundamental, amplitude, relative damping constant).
BELL_PARTIALS = ((1.0, 1.0, 1.0), (2.0, 0.32, 0.55), (3.0, 0.12, 0.4), (4.17, 0.05, 0.3))


def bell(frequency, start, decay, duration, samples):
    """Adds to `samples` a bell note that starts at `start` seconds and dies away with the `decay` constant."""
    first = int(start * RATE)
    attack = int(0.004 * RATE)
    for index in range(int(duration * RATE)):
        position = first + index
        if position >= len(samples):
            break
        time = index / RATE
        envelope = min(1.0, index / attack) if attack else 1.0
        value = 0.0
        for ratio, amplitude, damping in BELL_PARTIALS:
            value += amplitude * math.exp(-time / (decay * damping)) * math.sin(2 * math.pi * frequency * ratio * time)
        samples[position] += envelope * value


def tick(samples):
    """A short, clean tick, high but not harsh: a heavily damped sine wave and its octave."""
    attack = int(0.002 * RATE)
    for index in range(len(samples)):
        time = index / RATE
        envelope = min(1.0, index / attack) * math.exp(-time / 0.014)
        samples[index] += envelope * (math.sin(2 * math.pi * 1_760 * time) + 0.25 * math.sin(2 * math.pi * 3_520 * time))


def finish(samples, peak_db, fade_out):
    """Normalizes to the wanted peak level (in dBFS) and fades out the last `fade_out` seconds, without a click."""
    peak = max(abs(value) for value in samples) or 1.0
    gain = 10 ** (peak_db / 20) / peak
    fade = int(fade_out * RATE)
    for index in range(len(samples) - fade, len(samples)):
        samples[index] *= (len(samples) - index) / fade
    return [value * gain for value in samples]


def write(name, samples):
    os.makedirs(OUTPUT, exist_ok=True)
    frames = b"".join(struct.pack("<h", max(-32_767, min(32_767, round(value * 32_767)))) for value in samples)
    with tempfile.TemporaryDirectory() as directory:
        source = os.path.join(directory, name + ".wav")
        with wave.open(source, "wb") as file:
            file.setnchannels(1)
            file.setsampwidth(2)
            file.setframerate(RATE)
            file.writeframes(frames)
        target = os.path.join(OUTPUT, name + ".caf")
        subprocess.run(["afconvert", "-f", "caff", "-d", "LEI16", source, target], check=True)
    print(f"{os.path.relpath(target, ROOT)}: {len(samples) / RATE:.2f} s")


def main():
    if sys.platform != "darwin":
        sys.exit("afconvert only exists on macOS.")
    end = [0.0] * int(1.4 * RATE)
    bell(880.0, 0.0, 0.32, 1.4, end)  # A5, up to the final fade: no audible cut
    bell(1_318.51, 0.16, 0.45, 1.24, end)  # E6, a fifth above
    write("pulse-rest-end", finish(end, peak_db=-3, fade_out=0.08))

    beep = [0.0] * int(0.07 * RATE)
    tick(beep)
    write("pulse-rest-tick", finish(beep, peak_db=-6, fade_out=0.01))

    record = [0.0] * int(0.9 * RATE)
    bell(1_046.50, 0.0, 0.14, 0.9, record)  # C6
    bell(1_318.51, 0.07, 0.14, 0.83, record)  # E6
    bell(1_567.98, 0.14, 0.22, 0.76, record)  # G6, held a little longer
    bell(2_093.00, 0.21, 0.30, 0.69, record)  # C7: the chord settles
    write("pulse-record", finish(record, peak_db=-4, fade_out=0.08))


if __name__ == "__main__":
    main()
