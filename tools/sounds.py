"""Makes the sounds of the game: `sounds.py RECORDINGS game/sounds`. Needs NumPy and soundfile.

RECORDINGS holds one folder per source, unpacked; `README.md` names them and their licences.
Every ground gets a sheet of `TAKES` steps, `SLOT` seconds apart, each put together anew from
several contacts, so that no two sound alike. Songs of birds are sheets too. Loops of wind, leaves,
rain and surf are filtered noise, long enough that nobody hears them turn.
"""

import json
import sys
from pathlib import Path

import numpy as np
import soundfile as sf

RATE = 44100
TAKES = 16
SLOT = 0.75


def read(path: Path) -> np.ndarray:
    data, rate = sf.read(path, always_2d=True)
    return resample(data.mean(1), rate / RATE)


def resample(x: np.ndarray, speed: float) -> np.ndarray:
    count = max(int(len(x) / speed), 2)
    if speed > 1.0:
        x = band(x, 0.0, 0.45 * RATE / speed)
    return np.interp(np.arange(count) * speed, np.arange(len(x)), x)


def band(x: np.ndarray, low: float, high: float) -> np.ndarray:
    """Keeps the frequencies from `low` to `high`, with slopes of 12 dB an octave."""
    f = np.fft.rfftfreq(len(x), 1 / RATE)
    gain = 1 / np.sqrt(1 + (f / max(high, 1.0)) ** 4)
    if low > 0:
        gain = gain / np.sqrt(1 + (low / np.maximum(f, 1e-3)) ** 4)
    return np.fft.irfft(np.fft.rfft(x) * gain, len(x))


def loudness(x: np.ndarray) -> float:
    """Level of the loudest tenth of a second, bass counted for less as the ear does."""
    heard = band(x, 300.0, 9000.0) ** 2
    window = int(0.1 * RATE)
    return float(np.sqrt(np.convolve(heard, np.ones(window) / window, "same").max()) + 1e-9)


def trim(x: np.ndarray, keep: float = 0.6) -> np.ndarray:
    """From just before the contact to where it has died away."""
    level = np.sqrt(np.convolve(x**2, np.ones(220) / 220, "same"))
    heard = np.flatnonzero(level > 0.06 * level.max())
    start = max(heard[0] - 200, 0)
    out = x[start : min(heard[-1] + 1500, start + int(keep * RATE))].copy()
    out[:150] *= np.linspace(0, 1, 150)
    tail = min(1800, len(out) // 2)
    out[-tail:] *= np.linspace(1, 0, tail) ** 2
    return out / loudness(out)


def add(out: np.ndarray, x: np.ndarray, at: float) -> None:
    k = int(at * RATE)
    n = min(len(x), len(out) - k)
    if n > 0:
        out[k : k + n] += x[:n]


def thump(rng: np.random.Generator, tone: float) -> np.ndarray:
    """The weight of the body on soft ground."""
    t = np.arange(int(0.16 * RATE)) / RATE
    body = np.sin(2 * np.pi * tone * t * (1 - 0.8 * t)) * np.exp(-t * 34)
    return (body + 0.4 * band(rng.normal(size=len(t)), 50, 220) * np.exp(-t * 40)) * np.minimum(t * 250, 1)


# Clips, range of frequencies, level of the thump and its tone, number of loose bits after the step.
GROUNDS = {
    "litter": (["tinyworlds/**/leaves*", "nature/**/FootstepGrass0[1-9]*"], (180, 5200), 0.9, 78, (3, 7)),
    "needles": (["tinyworlds/**/leaves*", "nature/**/FootstepGrass0[1-3]*"], (120, 2600), 1.3, 70, (1, 3)),
    "grass": (["nature/**/FootstepGrass*", "nature/**/Foliage0[1-3]*"], (200, 3800), 1.0, 72, (0, 2)),
    "sand": (["fantozzi/**/flac/*Sand*"], (120, 3000), 0.8, 66, (0, 0)),
    "gravel": (["surfaces/**/gravel/*.ogg", "tinyworlds/**/gravel*"], (150, 5500), 0.5, 90, (0, 0)),
    "stone": (["fantozzi/**/flac/*Stone*"], (120, 3800), 0.5, 105, (0, 0)),
    "mud": (["tinyworlds/**/mud*", "surfaces/**/water/[1-4].ogg"], (90, 1900), 1.2, 62, (0, 0)),
    "water": (["surfaces/**/water/*.ogg"], (150, 5000), 0.4, 80, (0, 0)),
    "snow": (["snow/**/*.flac", "snowgravel/**/*snow_covered_gravel_[01]*"], (150, 4800), 0.7, 64, (0, 0)),
}


def step(rng: np.random.Generator, ground: str, clips: list[np.ndarray], bits: list[np.ndarray]) -> np.ndarray:
    _, (low, high), weight, tone, loose = GROUNDS[ground]
    out = np.zeros(int(SLOT * RATE))
    heel, toe = rng.choice(len(clips), 2, replace=len(clips) < 2)
    roll = rng.uniform(0.07, 0.13)
    add(out, resample(clips[heel], rng.uniform(0.86, 1.14)) * rng.uniform(0.7, 1.0), 0.004)
    add(out, resample(clips[toe], rng.uniform(0.9, 1.2)) * rng.uniform(0.35, 0.65), roll)
    for _ in range(rng.integers(loose[0], loose[1] + 1)):
        bit = bits[rng.integers(len(bits))]
        size = int(rng.uniform(0.03, 0.09) * RATE)
        start = rng.integers(0, max(len(bit) - size, 1))
        piece = bit[start : start + size]
        piece = resample(piece * np.hanning(len(piece)), rng.uniform(0.8, 1.3))
        add(out, piece * rng.uniform(0.1, 0.45), rng.uniform(0.02, 0.33))
    out = band(out, low, high)
    out /= loudness(out)
    add(out, thump(rng, tone * rng.uniform(0.9, 1.1)) * weight * rng.uniform(0.7, 1.1), 0.002)
    out[-2000:] *= np.linspace(1, 0, 2000)
    # A walker does not weigh the same on every step: a spread of some decibels.
    return out * rng.uniform(0.75, 1.15)


# Phrases of each song, in seconds of its recording, and the frequency they start at.
SONGS = {
    "blackbird": ([(1.3, 3.5), (6.7, 9.4), (13.7, 16.1), (21.6, 23.9)], 1300),
    "chiffchaff": ([(2.0, 6.0), (7.0, 12.8), (19.2, 24.6)], 2300),
    "robin": ([(0.6, 3.1), (6.2, 8.4), (11.6, 14.3), (17.1, 19.3), (23.4, 28.2), (35.2, 38.2)], 2000),
    "willow_warbler": ([(1.4, 1.95), (2.5, 3.05), (3.85, 4.4), (5.3, 5.95), (6.5, 7.1)], 2300),
    "wood_warbler": ([(0.8, 4.7), (12.0, 16.5)], 3000),
    "woodpecker": ([(8.4, 10.9), (20.9, 24.4)], 500),
}


def clean(x: np.ndarray, low: float) -> np.ndarray:
    """Takes away the steady noise of a recording, measured on its quietest tenth."""
    size, hop = 1024, 256
    window = np.hanning(size)
    x = np.pad(band(x, low, 12000.0), size)
    frames = np.stack([x[k : k + size] * window for k in range(0, len(x) - size, hop)])
    spectrum = np.fft.rfft(frames)
    power = np.abs(spectrum)
    floor = np.percentile(power[8:-8], 25, axis=0)
    share = np.clip((power - 3.0 * floor) / np.maximum(power, 1e-9), 0.0, 1.0)
    # Smoothed in time and frequency, or single points of noise would ring.
    for axis in (0, 1):
        share = sum(np.roll(share, k, axis) for k in (-2, -1, 0, 1, 2)) / 5
    out = np.zeros(len(x))
    for k, frame in enumerate(np.fft.irfft(spectrum * share, size)):
        out[k * hop : k * hop + size] += frame * window
    return out[size:-size] / 1.5


def turning(x: np.ndarray, fade: float) -> np.ndarray:
    """Folds the end over the beginning, so that the loop turns without a seam."""
    n = int(fade * RATE)
    t = np.linspace(0, 1, n)
    x = x.copy()
    x[:n] = x[:n] * np.sqrt(t) + x[-n:] * np.sqrt(1 - t)
    return x[:-n]


def slow(rng: np.random.Generator, count: int, seconds: float) -> np.ndarray:
    """A smooth random curve about 0 that changes every few `seconds`; it closes on itself."""
    points = max(int(count / RATE / seconds), 4)
    knots = rng.normal(size=points)
    at = np.arange(count) / count * points
    k = at.astype(int)
    f = at - k
    f = f * f * (3 - 2 * f)
    return knots[k % points] * (1 - f) + knots[(k + 1) % points] * f


def noise(rng: np.random.Generator, seconds: float, low: float, high: float) -> np.ndarray:
    # Made on a circle: the inverse transform of a spectrum has no seam.
    count = int(seconds * RATE)
    return band(rng.normal(size=count), low, high)


def swell(rng: np.random.Generator, count: int, seconds: float, depth: float) -> np.ndarray:
    return np.exp(depth * slow(rng, count, seconds))


def loops(rng: np.random.Generator, source: Path) -> dict[str, np.ndarray]:
    out = {}
    layers = [(60, 220, 1.0, 5.0, 0.5), (200, 600, 0.35, 2.6, 0.6), (600, 1500, 0.08, 1.7, 0.7)]
    out["wind"] = sum(gain * unit(noise(rng, 37, a, b)) * swell(rng, 37 * RATE, s, d) for a, b, gain, s, d in layers)
    layers = [(900, 2600, 1.0, 2.4, 0.55), (2200, 5000, 0.5, 1.3, 0.7)]
    out["leaves"] = sum(gain * unit(noise(rng, 41, a, b)) * swell(rng, 41 * RATE, s, d) for a, b, gain, s, d in layers)
    out["rain"] = rain(rng, 23)
    out["surf"] = surf(rng, 53)
    out["stream"] = stream(rng, 29, trim_none(source, "nature/**/Stream01*"))
    out["crickets"] = turning(band(trim_none(source, "crickets/a.mp3"), 1500, 6500), 0.3)
    cicada = trim_none(source, "birds_cicada/a.ogg")
    out["cicadas"] = turning(band(cicada[6 * RATE : 24 * RATE], 1500, 6500), 1.5)
    return out


def trim_none(source: Path, pattern: str) -> np.ndarray:
    return read(next(source.glob(pattern)))


def unit(x: np.ndarray) -> np.ndarray:
    return x / x.std()


def rain(rng: np.random.Generator, seconds: int) -> np.ndarray:
    out = 0.5 * unit(noise(rng, seconds, 500, 5000)) * swell(rng, seconds * RATE, 3.0, 0.15)
    for _ in range(seconds * 90):
        size = int(rng.uniform(0.004, 0.02) * RATE)
        t = np.arange(size) / size
        drop = np.sin(2 * np.pi * rng.uniform(700, 3200) * t * size / RATE) * np.exp(-6 * t) * np.minimum(20 * t, 1)
        k = np.arange(size) + rng.integers(0, len(out))
        out[k % len(out)] += drop * rng.exponential(0.8)
    return out


def surf(rng: np.random.Generator, seconds: int) -> np.ndarray:
    """Waves that break one after the other, each a rush that falls into a long hiss."""
    count = seconds * RATE
    out = 0.35 * unit(noise(rng, seconds, 60, 700))
    rush, hiss = unit(noise(rng, seconds, 90, 1100)), unit(noise(rng, seconds, 700, 4200))
    at = 0.0
    while at < seconds - 3:
        big = rng.uniform(0.5, 1.2)
        t = (np.arange(count) / RATE - at) % seconds
        out += rush * big * np.minimum(t / 1.6, 1) ** 2 * np.exp(-np.maximum(t - 1.6, 0) / 1.3)
        out += hiss * 0.45 * big * np.clip((t - 1.1) / 1.2, 0, 1) * np.exp(-np.maximum(t - 2.3, 0) / 2.4)
        at += rng.uniform(4.5, 8.0)
    return out


def stream(rng: np.random.Generator, seconds: int, clip: np.ndarray) -> np.ndarray:
    """A brook out of a short recording: pieces of it laid over each other at other speeds."""
    out = np.zeros(seconds * RATE)
    clip = band(clip, 250, 5000)
    for start in np.arange(0, seconds, 0.09):
        size = int(rng.uniform(0.35, 0.8) * RATE)
        k = rng.integers(0, len(clip) - size)
        piece = resample(clip[k : k + size] * np.hanning(size), rng.uniform(0.6, 1.25)) * rng.uniform(0.4, 1.0)
        out[(np.arange(len(piece)) + int(start * RATE)) % len(out)] += piece
    return out


def write(path: Path, x: np.ndarray, level: float | None = None) -> None:
    x = x * (level / x.std()) if level else x
    peak = np.abs(x).max()
    x = x * min(1.0, 0.95 / peak)
    with sf.SoundFile(path, "w", RATE, 1, format="OGG", subtype="VORBIS") as f:
        for k in range(0, len(x), RATE):
            f.write(x[k : k + RATE].astype(np.float32))


def sheet(takes: list[np.ndarray], slot: float) -> np.ndarray:
    out = np.zeros(int(slot * RATE) * len(takes))
    for k, take in enumerate(takes):
        add(out, take[: int(slot * RATE)], k * int(slot * RATE) / RATE)
    return out


def write_harm(source: Path, out: Path, slots: dict[str, float]) -> None:
    for name, (takes, slot) in harm(source).items():
        write(out / f"{name}.ogg", 0.2 * sheet([x / loudness(x) for x in takes], slot))
        slots[name] = slot


def hits(rng: np.random.Generator, source: Path) -> dict[str, tuple[list[np.ndarray], float]]:
    """Blows of the axe, falling trees, snapping twigs."""
    blows = [trim(read(p), 0.5) for p in sorted(source.glob("wood/**/impactwood*"))]
    cracks = [trim(read(p), 1.6) for p in sorted(source.glob("wood/**/crack*"))]
    chops = [band(x, 90, 4200) for x in sorted(blows, key=len)[:10]]
    twigs = []
    for x in cracks:
        k = int(np.abs(x).argmax())
        piece = resample(x[max(k - 300, 0) : k + int(0.07 * RATE)], rng.uniform(1.5, 2.0))
        twigs.append(band(piece * np.linspace(1, 0, len(piece)) ** 1.5, 700, 6000))
    falls = []
    for k in range(4):
        out = np.zeros(int(3.4 * RATE))
        for _ in range(9):
            add(out, cracks[rng.integers(len(cracks))] * rng.uniform(0.15, 0.6), rng.uniform(0, 1.3) ** 1.3)
        rush = noise(rng, 1.8, 300, 3500)
        add(out, unit(rush) * 0.35 * np.hanning(len(rush)), 0.5)
        add(out, thump(rng, 42) * 9 + 0, 1.75)
        add(out, resample(blows[k], 0.45) * 1.2, 1.76)
        falls.append(out)
    return {"chop": (chops, 0.6), "twig": (twigs, 0.2), "fall": (falls, 3.5)}


def harm(source: Path) -> dict[str, tuple[list[np.ndarray], float]]:
    """Blows on a body, wood that gives way, cloth that tears."""
    rng = np.random.default_rng(11)
    cracks = [trim(read(p), 0.8) for p in sorted(source.glob("wood/**/crack*"))]
    bodies, breaks, tears = [], [], []
    for _ in range(6):
        out = np.zeros(int(0.4 * RATE))
        add(out, thump(rng, rng.uniform(58, 80)) * 1.6, 0.003)
        slap = noise(rng, 0.09, 250, 1800)
        add(out, unit(slap) * 0.30 * np.exp(-np.arange(len(slap)) / RATE * 55), 0.0)
        cloth = noise(rng, 0.2, 700, 3200)
        add(out, unit(cloth) * 0.05 * np.exp(-np.arange(len(cloth)) / RATE * 18), 0.03)
        bodies.append(out)
    for k in range(6):
        out = np.zeros(int(1.1 * RATE))
        for _ in range(3):
            add(out, resample(cracks[rng.integers(len(cracks))], rng.uniform(0.55, 0.85)) * rng.uniform(0.4, 1.0), rng.uniform(0, 0.25))
        add(out, thump(rng, 52) * 2.0, 0.08)
        breaks.append(band(out, 60, 5000))
    for _ in range(4):
        size = int(rng.uniform(0.6, 0.9) * RATE)
        rip = noise(rng, size / RATE, 900, 7000)[:size]
        # Threads that part one after the other, faster and faster.
        beat = np.sin(2 * np.pi * np.cumsum(np.linspace(38, 95, len(rip))) / RATE)
        tears.append(unit(rip) * (0.35 + 0.65 * np.clip(beat, 0, 1)) * np.hanning(len(rip)) ** 0.5)
    return {"hit": (bodies, 0.4), "crack": (breaks, 1.1), "tear": (tears, 1.0)}


def main() -> None:
    source, out = Path(sys.argv[1]), Path(sys.argv[2])
    out.mkdir(parents=True, exist_ok=True)
    if "--harm" in sys.argv:
        # Only the sheets of `harm`, beside those that are there.
        slots = json.loads((out / "sheets.json").read_text(encoding="utf-8"))
        write_harm(source, out, slots)
        (out / "sheets.json").write_text(json.dumps(slots, indent=1) + "\n", encoding="utf-8", newline="\n")
        return
    rng = np.random.default_rng(7)
    slots = {}
    bits = [trim(read(p)) for p in sorted(source.glob("nature/**/Foliage*.wav"))]
    for ground, (patterns, *_) in GROUNDS.items():
        paths = sorted(p for pattern in patterns for p in source.glob(pattern) if "__MACOSX" not in str(p))
        clips = [trim(read(p)) for p in paths]
        write(out / f"step_{ground}.ogg", 0.16 * sheet([step(rng, ground, clips, bits) for _ in range(TAKES)], SLOT))
        slots[f"step_{ground}"] = SLOT
    for name, (phrases, low) in SONGS.items():
        whole = clean(trim_none(source, f"birds_{name}/a.ogg"), low)
        takes = []
        for a, b in phrases:
            x = whole[int(a * RATE) : int(b * RATE)].copy()
            fade = int(0.04 * RATE)
            x[:fade] *= np.linspace(0, 1, fade)
            x[-fade:] *= np.linspace(1, 0, fade)
            takes.append(x / loudness(x))
        slots[f"song_{name}"] = max(b - a for a, b in phrases) + 0.05
        write(out / f"song_{name}.ogg", 0.2 * sheet(takes, slots[f"song_{name}"]))
    for name, (takes, slot) in hits(rng, source).items():
        write(out / f"{name}.ogg", 0.2 * sheet([x / loudness(x) for x in takes], slot))
        slots[name] = slot
    write_harm(source, out, slots)
    for name, x in loops(rng, source).items():
        write(out / f"{name}.ogg", x, 0.1)
    (out / "sheets.json").write_text(json.dumps(slots, indent=1) + "\n", encoding="utf-8", newline="\n")


if __name__ == "__main__":
    main()
