"""Makes a woolly mammoth with its skeleton.

    python mammoth.py game/animals/mammoth.glb

Built like the bears, whose pieces and colours of vertices it shares (`bear.py`, `hunters.py`,
`beasts.py`). The model is 1 m at the shoulder and the game makes it three times as large. The shape is
set by eye after what frozen finds show: a high skull, a hump, a back that falls to the tail, small ears,
long tusks that turn inwards, and a skirt of hair. The trunk has four bones of its own.
"""

import sys

import beasts
import numpy as np
from bear import CLAW, EYE, MOUTH, SKIN, TOOTH, ball, outward
from beasts import normals, smooth
from hunters import sided, skeleton

STEP, FINE = 0.0165, 0.0095
SHAPE = {
    "bones": {
        "pelvis": (None, (0, 0.70, 0.36)),
        "spine": ("pelvis", (0, 0.73, 0.08)),
        "chest": ("spine", (0, 0.75, -0.18)),
        "neck1": ("chest", (0, 0.80, -0.36)),
        "neck2": ("neck1", (0, 0.86, -0.46)),
        "head": ("neck2", (0, 0.90, -0.55)),
        "jaw": ("head", (0, 0.735, -0.640)),
        "ear_l": ("head", (-0.115, 0.935, -0.585)),
        "ear_r": ("head", (0.115, 0.935, -0.585)),
        "tail": ("pelvis", (0, 0.72, 0.52)),
        "trunk1": ("head", (0, 0.800, -0.775)),
        "trunk2": ("trunk1", (0, 0.600, -0.825)),
        "trunk3": ("trunk2", (0, 0.400, -0.830)),
        "trunk4": ("trunk3", (0, 0.220, -0.835)),
    },
    "legs": {
        "fore1": ("chest", (0.145, 0.62, -0.300)),
        "fore2": ("fore1", (0.150, 0.385, -0.205)),
        "fore3": ("fore2", (0.140, 0.105, -0.275)),
        "hind1": ("pelvis", (0.130, 0.62, 0.350)),
        "hind2": ("hind1", (0.145, 0.360, 0.258)),
        "hind3": ("hind2", (0.135, 0.100, 0.370)),
    },
    "body": [
        ("pelvis", (0, 0.610, 0.40), (0, 0.625, 0.22), 0.200, 0.225, 0.92, 0.08),
        ("spine", (0, 0.620, 0.24), (0, 0.635, -0.05), 0.235, 0.255, 0.92, 0.08),
        ("chest", (0, 0.640, -0.04), (0, 0.670, -0.28), 0.255, 0.225, 0.86, 0.08),
        ("chest", (0, 0.855, -0.13), (0, 0.860, -0.28), 0.110, 0.115, 1.0, 0.10),
        ("neck1", (0, 0.775, -0.32), (0, 0.845, -0.48), 0.180, 0.160, 0.92, 0.08),
        ("neck2", (0, 0.845, -0.46), (0, 0.890, -0.57), 0.160, 0.150, 0.95, 0.07),
        # The dome of the skull, the brow, and the cheeks down to the mouth.
        ("head", (0, 1.030, -0.575), (0, 0.985, -0.630), 0.092, 0.105, 1.08, 0.07),
        ("head", (0, 0.930, -0.610), (0, 0.850, -0.700), 0.135, 0.105, 1.02, 0.06),
        ("head", (0, 0.850, -0.690), (0, 0.800, -0.765), 0.108, 0.080, 1.05, 0.05),
        ("jaw", (0, 0.735, -0.640), (0, 0.680, -0.725), 0.062, 0.034, 1.0, 0.030),
        ("trunk1", (0, 0.800, -0.770), (0, 0.605, -0.822), 0.080, 0.058, 1.0, 0.035),
        ("trunk2", (0, 0.600, -0.822), (0, 0.405, -0.830), 0.057, 0.045, 1.0, 0.020),
        ("trunk3", (0, 0.400, -0.830), (0, 0.225, -0.835), 0.045, 0.035, 1.0, 0.020),
        ("trunk4", (0, 0.220, -0.835), (0, 0.075, -0.845), 0.035, 0.026, 1.0, 0.020),
        ("tail", (0, 0.700, 0.545), (0, 0.560, 0.625), 0.034, 0.026, 1.0, 0.04),
        ("tail", (0, 0.560, 0.625), (0, 0.390, 0.640), 0.026, 0.030, 1.0, 0.02),
    ],
    "sides": [
        # Where the tusks leave the skull.
        ("head", (0.062, 0.835, -0.700), (0.082, 0.735, -0.765), 0.055, 0.043, 1.0, 0.035),
        ("fore1", (0.120, 0.720, -0.25), (0.148, 0.480, -0.240), 0.150, 0.115, 0.70, 0.07),
        ("fore1", (0.140, 0.560, -0.28), (0.150, 0.390, -0.212), 0.105, 0.092, 0.90, 0.05),
        ("fore2", (0.150, 0.390, -0.212), (0.140, 0.130, -0.272), 0.090, 0.073, 0.98, 0.04),
        ("fore3", (0.140, 0.095, -0.278), (0.140, 0.062, -0.290), 0.079, 0.081, 1.0, 0.03),
        ("hind1", (0.115, 0.620, 0.36), (0.142, 0.390, 0.275), 0.170, 0.108, 0.72, 0.07),
        ("hind2", (0.145, 0.370, 0.265), (0.136, 0.130, 0.360), 0.096, 0.069, 0.96, 0.04),
        ("hind3", (0.135, 0.090, 0.366), (0.135, 0.058, 0.352), 0.073, 0.075, 1.0, 0.03),
    ],
}


def ear(p, x):
    """A small leaf that hangs beside the skull."""
    q = p - np.array([0.150 * x, 0.880, -0.560])
    side, up, back = q[..., 0] * x, q[..., 1], q[..., 2]
    flat = np.sqrt((up / 0.072) ** 2 + ((back - 0.12 * up) / 0.048) ** 2)
    return np.maximum((flat - 1) * 0.045, np.abs(side - 0.25 * back - 0.1 * up) - 0.0085)


def tube(points, radii, sides=12):
    """A bent cone along many points, closed at both ends."""
    points = np.array(points, float)
    way = np.gradient(points, axis=0)
    way /= np.linalg.norm(way, axis=1, keepdims=True)
    side = np.cross(way, [0.02, 0.01, 1.0])
    side /= np.linalg.norm(side, axis=1, keepdims=True)
    up = np.cross(way, side)
    w = np.linspace(0, 2 * np.pi, sides, endpoint=False)
    rings = points[:, None] + np.array(radii)[:, None, None] * (np.cos(w)[None, :, None] * side[:, None] + np.sin(w)[None, :, None] * up[:, None])
    f = []
    for i in range(len(points) - 1):
        for k in range(sides):
            q = [i * sides + k, i * sides + (k + 1) % sides, (i + 1) * sides + (k + 1) % sides, (i + 1) * sides + k]
            f += [[q[0], q[1], q[2]], [q[0], q[2], q[3]]]
    last = (len(points) - 1) * sides
    for k in range(1, sides - 1):
        f += [[0, k + 1, k], [last, last + k, last + k + 1]]
    return rings.reshape(-1, 3), np.array(f)


def tusk(x):
    """Down and out from the skull, then forwards, up and in."""
    knots = np.array([[0.080, 0.745, -0.760], [0.125, 0.600, -0.830], [0.190, 0.470, -0.950], [0.225, 0.430, -1.110], [0.190, 0.500, -1.250], [0.105, 0.620, -1.310]])
    t = np.linspace(0, len(knots) - 1.0001, 26)
    padded = np.concatenate([2 * knots[:1] - knots[1:2], knots, 2 * knots[-1:] - knots[-2:-1]])
    out = []
    for v in t:
        k, s = int(v), v % 1
        a, b, c, d = padded[k : k + 4]
        out.append(0.5 * (2 * b + (c - a) * s + (2 * a - 5 * b + 4 * c - d) * s * s + (3 * b - a - 3 * c + d) * s**3))
    along = np.linspace(0, 1, len(t))
    return tube(np.array(out) * [x, 1, 1], 0.030 * (1 - along) ** 0.55 + 0.003)


def bare():
    """Eyes, tusks, nails, and the wet end of the trunk: bone, points, faces, and what it is."""
    out = [("trunk4", *ball((0, 0.066, -0.846), 0.021, (1.0, 0.5, 1.0)), SKIN), ("jaw", *ball((0, 0.728, -0.712), 0.026, (1.0, 0.4, 1.8)), MOUTH)]
    for s, x in (("l", -1), ("r", 1)):
        out.append(("head", *ball((0.1165 * x, 0.872, -0.712), 0.0125), EYE))
        out.append(("head", *tusk(x), TOOTH))
        for bone, at, r in (("fore3", (0.140, 0.026, -0.290), 0.079), ("hind3", (0.135, 0.026, 0.352), 0.073)):
            for a in (-0.75, 0.0, 0.75):
                out.append((f"{bone}_{s}", *ball((at[0] * x + r * np.sin(a), at[1], at[2] - r * np.cos(a)), 0.018, (1.0, 1.1, 0.6), 8), CLAW))
    return out


def colors(p, n):
    _, y, z = p.T
    trunk = smooth(-0.740, -0.800, z)
    legs = smooth(0.38, 0.18, y) * (1 - trunk)
    ears = np.minimum(ear(p, -1), ear(p, 1))
    # Long on flanks and belly, where it hangs as a skirt; short on face, trunk and feet.
    long = 0.62 + 0.95 * smooth(0.72, 0.48, y) * smooth(-0.42, -0.25, z)
    long = long * (1 - 0.60 * legs) * (1 - 0.72 * smooth(-0.62, -0.74, z)) * (1 - 0.8 * smooth(0.08, 0.03, y))
    long = long + 0.45 * smooth(0.96, 1.08, y) * smooth(-0.72, -0.60, z) * smooth(-0.40, -0.50, z)
    long = long * (1 - 0.6 * smooth(0.010, 0.0, ears))
    long = np.where((z > 0.58) & (y < 0.52), 1.3, long)
    kind = np.zeros(len(p))
    kind[(y < 0.012) & (n[:, 1] < -0.4)] = SKIN
    pale = 0.55 * trunk + 0.5 * smooth(0.010, 0.0, ears)
    return np.stack([np.clip(pale, 0, 1), np.where(kind > 0, 0, long) / 1.6, legs, kind], 1)


def main(to):
    bones = skeleton(SHAPE)
    names = list(bones)
    every = [*SHAPE["body"], *sided(SHAPE["sides"])]
    ears = [lambda p, x=x: ear(p, x) for x in (-1, 1)]
    meshes = []
    for name, low, high, step in (("body", [-0.42, -0.03, -0.530], [0.42, 1.18, 0.74], STEP), ("face", [-0.26, 0.02, -0.96], [0.26, 1.20, -0.505], FINE)):
        points, faces = beasts.surface(*beasts.union(every, low, high, step, ears if name == "face" else (), None), step)
        four, share = beasts.weights(points, names, every, {"ear_l": ear(points, -1) - 0.004, "ear_r": ear(points, 1) - 0.004})
        n = normals(points, faces)
        meshes.append((name, points, faces, n, colors(points, n), four, share))
    pieces, count = [], 0
    for bone, p, f, kind in bare():
        f = outward(p, f)
        pieces.append((p, f + count, normals(p, f), np.tile([0, 0, 0, kind], (len(p), 1)), *beasts.whole(len(p), names.index(bone))))
        count += len(p)
    meshes.append(("bare", *(np.concatenate(k) for k in zip(*pieces))))
    for m in meshes:
        print(f"mammoth {m[0]}: {len(m[1])} points, {len(m[2])} triangles")
    out = [(name, p, f, n, {"uv": p[:, [1, 2]], "uv2": np.stack([p[:, 0], 0 * p[:, 0]], 1), "color": color}, four, share) for name, p, f, n, color, four, share in meshes]
    beasts.write(to, "mammoth.py", bones, out)


if __name__ == "__main__":
    main(sys.argv[1])
