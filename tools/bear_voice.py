"""Makes the voice of the bears: `bear_voice.py game/sounds`. Needs NumPy only.

No recording is used: a growl is a train of rough pulses from the throat, a huff is breath, and both
go through the hollows of throat and muzzle, which are a few resonances.
"""

import sys
import wave

import numpy as np

RATE = 32000


def hollow(x, peaks):
    """Lets through what throat and muzzle ring with: frequency, width and strength of each."""
    f = np.fft.rfftfreq(len(x), 1 / RATE)
    gain = sum(k / np.sqrt(1 + ((f - at) / wide) ** 2) for at, wide, k in peaks)
    return np.fft.irfft(np.fft.rfft(x) * gain, len(x))


def shape(seconds, keys):
    t = np.arange(int(seconds * RATE)) / RATE
    return np.interp(t, *zip(*keys))


def throat(pitch, rough, random):
    """Pulses at a pitch in Hz that wavers, each of another strength."""
    count = len(pitch)
    slow = np.interp(np.arange(count), np.arange(count // 400 + 2) * 400, random.normal(size=count // 400 + 2))
    phase = np.cumsum(pitch * (1 + rough * slow)) / RATE
    beat = np.floor(phase).astype(int)
    strength = random.uniform(0.35, 1.0, beat.max() + 1)[beat]
    within = phase - beat
    return strength * np.exp(-within * 7.0) * np.sin(2 * np.pi * within * 1.5)


def save(folder, name, x):
    x = np.tanh(1.6 * x / np.abs(x).max()) / np.tanh(1.6)
    edge = int(0.01 * RATE)
    x[:edge] *= np.linspace(0, 1, edge)
    x[-edge:] *= np.linspace(1, 0, edge)
    with wave.open(f"{folder}/bear_{name}.wav", "wb") as out:
        out.setnchannels(1)
        out.setsampwidth(2)
        out.setframerate(RATE)
        out.writeframes((x * 0.85 * 32767).astype("<i2").tobytes())


def main(folder):
    random = np.random.default_rng(3)
    loud = shape(1.1, [(0, 0), (0.03, 1), (0.16, 0.25), (0.24, 0), (0.34, 0), (0.37, 0.9), (0.50, 0.2), (0.58, 0), (0.7, 0), (0.73, 0.6), (0.95, 0.05), (1.1, 0)])
    breath = random.normal(size=len(loud))
    save(folder, "huff", loud * (hollow(breath, [(420, 160, 1.0), (1150, 320, 0.45), (2600, 900, 0.12)]) + 0.5 * hollow(throat(0 * loud + 58, 0.08, random), [(200, 90, 1.0)])))
    loud = shape(2.0, [(0, 0), (0.25, 0.7), (0.8, 1), (1.5, 0.75), (2.0, 0)])
    deep = throat(shape(2.0, [(0, 46), (0.8, 60), (2.0, 42)]), 0.10, random)
    save(folder, "growl", loud * (hollow(deep, [(170, 70, 1.0), (430, 130, 0.7), (950, 260, 0.25)]) + 0.10 * hollow(random.normal(size=len(loud)), [(700, 400, 1.0)]) * (0.4 + np.abs(deep))))
    loud = shape(2.6, [(0, 0), (0.30, 0.35), (0.7, 1), (1.7, 0.9), (2.6, 0)])
    pitch = shape(2.6, [(0, 60), (0.7, 105), (1.6, 92), (2.6, 55)])
    voice = throat(pitch, 0.14, random) + 0.6 * throat(pitch * 0.51, 0.10, random)
    save(folder, "roar", loud * (hollow(voice, [(260, 110, 1.0), (620, 170, 0.9), (1300, 330, 0.45), (2700, 800, 0.12)]) + 0.16 * hollow(random.normal(size=len(loud)), [(900, 600, 1.0)]) * (0.3 + np.abs(voice))))


if __name__ == "__main__":
    main(sys.argv[1])
