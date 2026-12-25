"""Voice, music and ambience levels in dB while someone speaks, a line per phrase."""
import os, re, wave
import numpy as np
T = os.environ["WORK"] + "/cut"
def load(n):
    w = wave.open(f"{T}/{n}.wav"); a = np.frombuffer(w.readframes(w.getnframes()), "<i2").reshape(-1, 2) / 32768
    return a, w.getframerate()
S = {n: load(n) for n in ("talk", "music", "amb")}
db = lambda x: 20 * np.log10(np.sqrt(np.mean(x ** 2)) + 1e-6)
sec = lambda s: sum(float(p) * f for p, f in zip(s.split(":"), (3600, 60, 1)))
for l in open(f"{T}/subs.ass", encoding="utf-8"):
    m = re.match(r"Dialogue: 0,([^,]+),([^,]+),Say,\{.*?\}(.*)", l)
    if m:
        a, b = sec(m[1]), sec(m[2]); r = [db(x[int(a * k):int(b * k)]) for x, k in S.values()]
        print(f"{a:6.1f}-{b:6.1f} voice {r[0]:6.1f} music {r[1]:6.1f} amb {r[2]:6.1f}  over {r[0] - max(r[1:]):5.1f}  {m[3]}")
