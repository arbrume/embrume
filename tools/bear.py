"""Makes a bear with its skeleton: a black bear, or a far heavier one.

    python bear.py black game/animals/black_bear.glb
    python bear.py great game/animals/great_bear.glb

Built like the deer (`beasts.py`): round cones about the bones, melted together. Measures are those of
a black bear of 0.9 m at the shoulder, set by eye. The body is coarse, the head fine, with a mouth that
opens. The game grows the fur (`game/shaders/pelt.gdshader`). It looks to -Z.

COLOR tells the fur: red the pale muzzle, green the length of the hair, blue the dark of the legs, and
alpha what is not fur: 0.2 bare skin, 0.4 eye, 0.6 claw, 0.8 tooth, 1 the inside of the mouth.
"""

import sys

import beasts
import numpy as np
from beasts import normals, smooth

STEP, FINE = 0.0140, 0.0066
SKIN, EYE, CLAW, TOOTH, MOUTH = 0.2, 0.4, 0.6, 0.8, 1.0
BONES = {
    "pelvis": (None, (0, 0.74, 0.46)),
    "spine": ("pelvis", (0, 0.75, 0.14)),
    "chest": ("spine", (0, 0.73, -0.20)),
    "neck1": ("chest", (0, 0.72, -0.47)),
    "neck2": ("neck1", (0, 0.77, -0.65)),
    "head": ("neck2", (0, 0.81, -0.81)),
    "jaw": ("head", (0, 0.768, -0.875)),
    "ear_l": ("head", (-0.080, 0.905, -0.845)),
    "ear_r": ("head", (0.080, 0.905, -0.845)),
    "tail": ("pelvis", (0, 0.74, 0.68)),
}
for side, x in (("l", -1), ("r", 1)):
    BONES |= {
        f"fore1_{side}": ("chest", (0.165 * x, 0.62, -0.42)),
        f"fore2_{side}": (f"fore1_{side}", (0.185 * x, 0.40, -0.31)),
        f"fore3_{side}": (f"fore2_{side}", (0.160 * x, 0.095, -0.37)),
        f"hind1_{side}": ("pelvis", (0.130 * x, 0.67, 0.44)),
        f"hind2_{side}": (f"hind1_{side}", (0.165 * x, 0.40, 0.31)),
        f"hind3_{side}": (f"hind2_{side}", (0.145 * x, 0.105, 0.47)),
    }


def parts(great):
    """Bone, ends, radii at the ends, how much narrower than tall, and how far it melts into the others."""
    g = 1.0 if great else 0.0
    out = [
        ("pelvis", (0, 0.655, 0.53), (0, 0.66, 0.26), 0.215 + 0.01 * g, 0.225, 0.90, 0.07),
        ("pelvis", (0, 0.60, 0.62), (0, 0.66, 0.50), 0.13, 0.17, 1.0, 0.07),
        ("spine", (0, 0.622, 0.28), (0, 0.615, -0.05), 0.232, 0.245, 0.93, 0.07),
        ("chest", (0, 0.60, -0.02), (0, 0.61, -0.36), 0.245, 0.225 + 0.02 * g, 0.88, 0.07),
        ("chest", (0, 0.76 + 0.04 * g, -0.16), (0, 0.765 + 0.05 * g, -0.42), 0.09 + 0.04 * g, 0.105 + 0.045 * g, 0.95, 0.09),
        ("chest", (0, 0.56, -0.38), (0, 0.63, -0.55), 0.16 + 0.02 * g, 0.13 + 0.02 * g, 0.9, 0.07),
        ("neck1", (0, 0.69, -0.42), (0, 0.745, -0.66), 0.185 + 0.03 * g, 0.150 + 0.025 * g, 0.92, 0.07),
        ("neck2", (0, 0.745, -0.64), (0, 0.80, -0.82), 0.150 + 0.025 * g, 0.115 + 0.012 * g, 0.95, 0.06),
        ("head", (0, 0.822, -0.84), (0, 0.818, -0.905), 0.116, 0.098, 1.04, 0.045),
        ("head", (0, 0.822, -0.905), (0, 0.800, -0.985), 0.076, 0.060, 0.98, 0.04),
        ("head", (0, 0.795, -0.985), (0, 0.783, -1.100), 0.057, 0.046, 0.98, 0.03),
        ("head", (0, 0.790, -1.105), (0, 0.790, -1.122), 0.036, 0.031, 1.08, 0.015),
        ("jaw", (0, 0.752, -0.895), (0, 0.741, -1.085), 0.038, 0.025, 1.45, 0.012),
        ("tail", (0, 0.70, 0.70), (0, 0.63, 0.755), 0.042, 0.026, 1.0, 0.03),
    ]
    for s, x in (("l", -1), ("r", 1)):
        out += [
            ("head", (0.052 * x, 0.792, -0.865), (0.044 * x, 0.782, -0.935), 0.078, 0.056, 1.0, 0.04),
            ("head", (0.036 * x, 0.853, -0.955), (0.030 * x, 0.838, -0.985), 0.026, 0.022, 1.0, 0.03),
            (f"fore1_{s}", (0.135 * x, 0.74, -0.30), (0.180 * x, 0.50, -0.37), 0.115 + 0.03 * g, 0.110 + 0.02 * g, 0.66, 0.06),
            (f"fore1_{s}", (0.160 * x, 0.60, -0.42), (0.185 * x, 0.41, -0.325), 0.095 + 0.02 * g, 0.082 + 0.012 * g, 0.80, 0.05),
            (f"fore2_{s}", (0.185 * x, 0.41, -0.315), (0.165 * x, 0.13, -0.365), 0.080 + 0.012 * g, 0.056 + 0.008 * g, 0.90, 0.045),
            (f"fore3_{s}", (0.160 * x, 0.095, -0.372), (0.157 * x, 0.048, -0.445), 0.052 + 0.006 * g, 0.044 + 0.004 * g, 1.22, 0.03),
            (f"hind1_{s}", (0.120 * x, 0.66, 0.46), (0.165 * x, 0.43, 0.345), 0.175, 0.105, 0.66, 0.06),
            (f"hind1_{s}", (0.125 * x, 0.58, 0.56), (0.155 * x, 0.42, 0.40), 0.11, 0.08, 0.7, 0.06),
            (f"hind2_{s}", (0.165 * x, 0.41, 0.33), (0.147 * x, 0.14, 0.455), 0.092, 0.052, 0.88, 0.045),
            (f"hind3_{s}", (0.145 * x, 0.075, 0.480), (0.145 * x, 0.042, 0.345), 0.052, 0.041, 1.18, 0.03),
        ]
        for k in range(5):
            a = (k - 2) * 0.021
            back = 0.006 * abs(k - 2)
            out.append((f"fore3_{s}", (0.157 * x + a * 0.85, 0.036, -0.455 + back), (0.157 * x + a * 1.12, 0.024, -0.505 + back), 0.0205, 0.0165, 1.0, 0.010))
            out.append((f"hind3_{s}", (0.145 * x + a * 0.80, 0.034, 0.335 + back), (0.145 * x + a * 1.05, 0.023, 0.285 + back), 0.0195, 0.0155, 1.0, 0.010))
    return out


def ear(p, x, big):
    """A round, thick cup on the side of the skull."""
    q = p - np.array([0.092 * x, 0.934, -0.840])
    turned = np.array([0.55 * x, 0.18, -0.82])
    turned /= np.linalg.norm(turned)
    out = q @ turned
    flat = np.linalg.norm(q - out[..., None] * turned, axis=-1)
    r = 0.043 * big
    return np.maximum(np.sqrt(flat**2 + (2.6 * (out + 5.0 * (flat**2 - r * r * 0.4))) ** 2) - r, -(q[..., 1] + 0.04))


def mouth(p):
    """What is cut out between the jaws, wide at the lips."""
    y = 0.770 - 0.09 * (-p[..., 2] - 0.90)
    return np.maximum(np.maximum(np.abs(p[..., 1] - y) - 0.0062, np.abs(p[..., 0]) - 0.09), np.maximum(p[..., 2] + 0.925, -p[..., 2] - 1.2))


def ball(at, r, squash=(1, 1, 1), n=12):
    a, b = np.meshgrid(np.linspace(0, np.pi, n), np.linspace(0, 2 * np.pi, 2 * n, endpoint=False), indexing="ij")
    p = np.stack([np.sin(a) * np.cos(b), np.cos(a), np.sin(a) * np.sin(b)], -1).reshape(-1, 3)
    f = []
    for i in range(n - 1):
        for k in range(2 * n):
            q = [i * 2 * n + k, i * 2 * n + (k + 1) % (2 * n), (i + 1) * 2 * n + (k + 1) % (2 * n), (i + 1) * 2 * n + k]
            f += [[q[0], q[1], q[2]], [q[0], q[2], q[3]]]
    return p * r * np.array(squash) + at, np.array(f)


def spike(points, radius, sides=7):
    """A claw or a tooth: a bent cone through three points."""
    a, b, c = np.array(points, float)
    rows, f = [], []
    for i, t in enumerate(np.linspace(0, 1, 6)):
        at = (1 - t) ** 2 * a + 2 * t * (1 - t) * b + t * t * c
        way = (1 - t) * (b - a) + t * (c - b)
        way /= np.linalg.norm(way)
        side = np.cross(way, [1, 0.01, 0.02])
        side /= np.linalg.norm(side)
        up = np.cross(way, side)
        w = np.linspace(0, 2 * np.pi, sides, endpoint=False)[:, None]
        rows.append(at + radius * (1 - t) ** 0.7 * (np.cos(w) * side + np.sin(w) * up))
        if i:
            for k in range(sides):
                q = [(i - 1) * sides + k, (i - 1) * sides + (k + 1) % sides, i * sides + (k + 1) % sides, i * sides + k]
                f += [[q[0], q[1], q[2]], [q[0], q[2], q[3]]]
    return np.concatenate(rows), np.array(f)


def outward(p, f):
    """Turns the faces of a closed piece to the outside."""
    q = p[f] - p.mean(0)
    return f if (np.cross(q[:, 0], q[:, 1]) * q[:, 2]).sum() > 0 else f[:, ::-1]


def bare(great):
    """Eyes, nose, claws, teeth and tongue: bone, points, faces, and what it is."""
    out = [("head", *ball((0, 0.797, -1.137), 0.021, (1.25, 0.85, 0.75)), SKIN), ("jaw", *ball((0, 0.757, -0.99), 0.024, (1.0, 0.35, 3.2)), MOUTH)]
    long = 1.35 if great else 1.0
    for s, x in (("l", -1), ("r", 1)):
        out.append(("head", *ball((0.060 * x, 0.846, -0.957), 0.0125), EYE))
        for k in range(5):
            a, back = (k - 2) * 0.021, 0.006 * abs(k - 2)
            fore = np.array([0.157 * x + a * 1.14, 0.030, -0.512 + back])
            hind = np.array([0.145 * x + a * 1.07, 0.028, 0.281 + back])
            out.append((f"fore3_{s}", *spike([fore, fore + [0, 0.006, -0.024 * long], fore + [0, -0.024, -0.040 * long]], 0.0065), CLAW))
            out.append((f"hind3_{s}", *spike([hind, hind + [0, 0.004, -0.016 * long], hind + [0, -0.020, -0.026 * long]], 0.0055), CLAW))
        up, low = np.array([0.021 * x, 0.768, -1.088]), np.array([0.017 * x, 0.750, -1.076])
        out.append(("head", *spike([up, up + [0.002 * x, -0.012, -0.002], up + [0, -0.030, 0.004]], 0.0062), TOOTH))
        out.append(("jaw", *spike([low, low + [0.001 * x, 0.010, -0.003], low + [0, 0.026, 0.002]], 0.0056), TOOTH))
        for k in range(4):
            back = np.array([0.026 * x + 0.004 * k * x, 0.766 + 0.0015 * k, -1.055 + 0.030 * k])
            out.append(("head", *spike([back, back + [0, -0.006, 0], back + [0, -0.013, 0]], 0.0065), TOOTH))
    return out


def colors(p, n, great):
    _, y, z = p.T
    muzzle = smooth(-0.965, -1.005, z) * smooth(0.70, 0.72, y)
    legs = smooth(0.42, 0.22, y)
    long = 1 - 0.80 * smooth(-0.80, -0.94, z)
    long = long * (1 - 0.92 * smooth(-0.99, -1.06, z)) * (1 - 0.62 * legs)
    long = long * (1 - 0.8 * smooth(0.085, 0.03, y))
    long = long * (1 - 0.7 * smooth(0.012, 0.0, np.minimum(ear(p, -1, 1.0), ear(p, 1, 1.0))) * smooth(0.90, 0.92, y))
    if great:
        # A mane over neck and shoulders.
        long = long * (1 + 0.55 * smooth(0.0, -0.25, z) * smooth(-0.86, -0.70, z) * smooth(0.55, 0.75, y))
    kind = np.zeros(len(p))
    kind[mouth(p) < 0.004] = MOUTH
    kind[(y < 0.016) & (n[:, 1] < -0.4)] = SKIN
    long = np.where(kind > 0, 0, long)
    return np.stack([muzzle, long / 1.6, legs, kind], 1)


def blunt(p):
    """Makes the muzzle shorter and deeper than it is laid out above."""
    out = p.copy()
    ahead = np.minimum(p[:, 2] + 0.93, 0)
    out[:, 2] = p[:, 2] - 0.24 * ahead
    out[:, 1] = 0.775 + (p[:, 1] - 0.775) * (1 + 0.16 * smooth(0.0, -0.08, ahead) * smooth(0.68, 0.70, p[:, 1]))
    return out


def main(which, to):
    great = which == "great"
    names = list(BONES)
    every = parts(great)
    ears = [lambda p, x=x: ear(p, x, 0.82 if great else 1.0) for x in (-1, 1)]
    meshes = []
    # The two pieces overlap a little in the neck, under the fur.
    for name, low, high, step in (("body", [-0.40, -0.03, -0.765], [0.40, 1.10, 0.86], STEP), ("face", [-0.20, 0.60, -1.20], [0.20, 1.02, -0.745], FINE)):
        points, faces = beasts.surface(*beasts.union(every, low, high, step, ears if name == "face" else (), mouth if name == "face" else None), step)
        four, share = beasts.weights(points, names, every, {"ear_l": ear(points, -1, 1.0) - 0.004, "ear_r": ear(points, 1, 1.0) - 0.004})
        n = normals(points, faces)
        meshes.append((name, points, faces, n, colors(points, n, great), four, share))
    pieces, count = [], 0
    for bone, p, f, kind in bare(great):
        f = outward(p, f)
        color = np.tile([0, 0, 0, kind], (len(p), 1))
        pieces.append((p, f + count, normals(p, f), color, *beasts.whole(len(p), names.index(bone))))
        count += len(p)
    meshes.append(("bare", *(np.concatenate(k) for k in zip(*pieces))))
    for m in meshes:
        print(f"{which} {m[0]}: {len(m[1])} points, {len(m[2])} triangles")
    out = [(name, blunt(p), f, n, {"uv": p[:, [1, 2]], "uv2": np.stack([p[:, 0], 0 * p[:, 0]], 1), "color": color}, four, share) for name, p, f, n, color, four, share in meshes]
    beasts.write(to, "bear.py", BONES, out)


if __name__ == "__main__":
    main(*sys.argv[1:3])
