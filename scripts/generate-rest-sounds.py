#!/usr/bin/env python3
"""Génère les sons de la séance de Pulse (#186) dans Pulse/Sounds, à la racine du paquet de l'app :

- pulse-rest-end.caf : deux notes de cloche montantes (la5 puis mi6), 1,4 s. L'écran de séance le joue à la fin du repos, et la
  notification de fin de repos le reprend (`UNNotificationSound(named:)`, fichier de moins de 30 s dans le paquet de l'app).
- pulse-rest-tick.caf : un tic bref (70 ms), pour chacune des trois dernières secondes avec « Bips 3-2-1 ».
- pulse-record.caf : trois notes de cloche qui montent vite (do6, mi6, sol6) et un do7 qui scintille, 0,9 s. L'écran de séance
  le joue à la validation d'une série qui bat un record (« Son des records »).

Synthèse additive sans dépendance (bibliothèque standard), PCM 16 bits mono à 44,1 kHz, puis `afconvert -f caff -d LEI16`
(macOS). Le résultat est déterministe : relancer le script redonne les mêmes fichiers.

Usage : scripts/generate-rest-sounds.py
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

# Les partiels d'une petite cloche douce : (rapport à la fondamentale, amplitude, constante d'amortissement relative).
BELL_PARTIALS = ((1.0, 1.0, 1.0), (2.0, 0.32, 0.55), (3.0, 0.12, 0.4), (4.17, 0.05, 0.3))


def bell(frequency, start, decay, duration, samples):
    """Ajoute à `samples` une note de cloche qui commence à `start` secondes et s'éteint avec la constante `decay`."""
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
    """Un tic court et net, aigu mais sans dureté : une sinusoïde très amortie et son octave."""
    attack = int(0.002 * RATE)
    for index in range(len(samples)):
        time = index / RATE
        envelope = min(1.0, index / attack) * math.exp(-time / 0.014)
        samples[index] += envelope * (math.sin(2 * math.pi * 1_760 * time) + 0.25 * math.sin(2 * math.pi * 3_520 * time))


def finish(samples, peak_db, fade_out):
    """Normalise au niveau de crête voulu (en dBFS) et ferme les dernières `fade_out` secondes en fondu, sans clic."""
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
    print(f"{os.path.relpath(target, ROOT)} : {len(samples) / RATE:.2f} s")


def main():
    if sys.platform != "darwin":
        sys.exit("afconvert n'existe que sur macOS.")
    end = [0.0] * int(1.4 * RATE)
    bell(880.0, 0.0, 0.32, 1.4, end)  # la5, jusqu'au fondu final : pas de coupure audible
    bell(1_318.51, 0.16, 0.45, 1.24, end)  # mi6, une quinte au-dessus
    write("pulse-rest-end", finish(end, peak_db=-3, fade_out=0.08))

    beep = [0.0] * int(0.07 * RATE)
    tick(beep)
    write("pulse-rest-tick", finish(beep, peak_db=-6, fade_out=0.01))

    record = [0.0] * int(0.9 * RATE)
    bell(1_046.50, 0.0, 0.14, 0.9, record)  # do6
    bell(1_318.51, 0.07, 0.14, 0.83, record)  # mi6
    bell(1_567.98, 0.14, 0.22, 0.76, record)  # sol6, tenu un peu plus
    bell(2_093.00, 0.21, 0.30, 0.69, record)  # do7 : l'accord se pose
    write("pulse-record", finish(record, peak_db=-4, fade_out=0.08))


if __name__ == "__main__":
    main()
