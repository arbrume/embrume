"""Makes the hunters that walk on their toes, with their skeleton: a grey wolf and a sabre-toothed cat.

    python hunters.py wolf game/animals/wolf.glb
    python hunters.py cat game/animals/sabre_cat.glb

Built like the bears, whose pieces and colours of vertices it shares (`bear.py`, `beasts.py`). Measures
are set by eye: a wolf of 0.8 m at the shoulder, a cat of 1 m with heavy shoulders, a short tail and
canines that reach below the jaw. COLOR red is the pale of muzzle, throat and belly here.
"""

import sys

import beasts
import numpy as np
from bear import CLAW, EYE, MOUTH, SKIN, TOOTH, ball, outward, spike
from beasts import normals, smooth

STEP, FINE = 0.0125, 0.0052

WOLF = {
    "bones": {
        "pelvis": (None, (0, 0.735, 0.36)),
        "spine": ("pelvis", (0, 0.75, 0.10)),
        "chest": ("spine", (0, 0.74, -0.16)),
        "neck1": ("chest", (0, 0.75, -0.36)),
        "neck2": ("neck1", (0, 0.83, -0.49)),
        "head": ("neck2", (0, 0.90, -0.61)),
        "jaw": ("head", (0, 0.868, -0.665)),
        "ear_l": ("head", (-0.050, 0.965, -0.625)),
        "ear_r": ("head", (0.050, 0.965, -0.625)),
        "tail": ("pelvis", (0, 0.735, 0.49)),
    },
    "legs": {
        "fore1": ("chest", (0.085, 0.62, -0.345)),
        "fore2": ("fore1", (0.098, 0.46, -0.215)),
        "fore3": ("fore2", (0.090, 0.175, -0.262)),
        "fore4": ("fore3", (0.090, 0.055, -0.290)),
        "hind1": ("pelvis", (0.080, 0.685, 0.355)),
        "hind2": ("hind1", (0.105, 0.445, 0.225)),
        "hind3": ("hind2", (0.090, 0.215, 0.455)),
        "hind4": ("hind3", (0.090, 0.055, 0.405)),
    },
    "body": [
        ("pelvis", (0, 0.70, 0.42), (0, 0.70, 0.26), 0.108, 0.115, 0.82, 0.05),
        ("spine", (0, 0.69, 0.24), (0, 0.675, -0.02), 0.112, 0.138, 0.80, 0.05),
        ("chest", (0, 0.665, -0.04), (0, 0.655, -0.28), 0.146, 0.142, 0.76, 0.05),
        ("chest", (0, 0.74, -0.10), (0, 0.745, -0.34), 0.085, 0.085, 0.85, 0.05),
        ("chest", (0, 0.63, -0.28), (0, 0.67, -0.40), 0.120, 0.095, 0.78, 0.05),
        ("neck1", (0, 0.72, -0.34), (0, 0.81, -0.49), 0.118, 0.098, 0.86, 0.05),
        ("neck2", (0, 0.81, -0.48), (0, 0.875, -0.60), 0.098, 0.080, 0.92, 0.04),
        ("head", (0, 0.905, -0.625), (0, 0.900, -0.690), 0.072, 0.058, 1.10, 0.03),
        ("head", (0, 0.893, -0.690), (0, 0.880, -0.745), 0.050, 0.036, 1.0, 0.025),
        ("head", (0, 0.876, -0.745), (0, 0.868, -0.835), 0.034, 0.025, 0.95, 0.02),
        ("jaw", (0, 0.848, -0.680), (0, 0.840, -0.815), 0.024, 0.013, 1.25, 0.010),
        ("tail", (0, 0.72, 0.47), (0, 0.58, 0.60), 0.030, 0.050, 1.0, 0.03),
        ("tail", (0, 0.58, 0.60), (0, 0.36, 0.665), 0.050, 0.016, 1.0, 0.02),
    ],
    "sides": [
        ("head", (0.036, 0.885, -0.655), (0.026, 0.872, -0.715), 0.040, 0.028, 1.0, 0.025),
        ("fore1", (0.070, 0.70, -0.27), (0.088, 0.55, -0.31), 0.085, 0.070, 0.60, 0.045),
        ("fore1", (0.085, 0.60, -0.33), (0.098, 0.47, -0.225), 0.066, 0.047, 0.72, 0.035),
        ("fore2", (0.098, 0.465, -0.222), (0.091, 0.19, -0.258), 0.045, 0.027, 0.84, 0.025),
        ("fore3", (0.090, 0.185, -0.258), (0.090, 0.06, -0.284), 0.027, 0.023, 0.95, 0.015),
        ("fore4", (0.090, 0.040, -0.285), (0.090, 0.028, -0.325), 0.030, 0.027, 1.10, 0.012),
        ("hind1", (0.072, 0.67, 0.36), (0.100, 0.46, 0.245), 0.110, 0.058, 0.58, 0.045),
        ("hind1", (0.076, 0.60, 0.43), (0.098, 0.46, 0.27), 0.070, 0.050, 0.62, 0.04),
        ("hind2", (0.103, 0.45, 0.235), (0.091, 0.23, 0.445), 0.056, 0.024, 0.74, 0.025),
        ("hind3", (0.090, 0.225, 0.452), (0.090, 0.06, 0.408), 0.026, 0.022, 0.95, 0.012),
        ("hind4", (0.090, 0.038, 0.405), (0.090, 0.027, 0.362), 0.028, 0.026, 1.10, 0.012),
    ],
    # Paws: middle at the toes, half width, length of the claws.
    "paws": {"fore4": ((0.090, 0.024, -0.338), 0.019, 0.013), "hind4": ((0.090, 0.024, 0.349), 0.018, 0.012)},
    "ear": {"at": (0.047, 0.985, -0.628), "wide": 0.038, "tall": 0.062, "out": 0.30},
    "nose": ((0, 0.876, -0.855), 0.0125),
    "eye": ((0.0565, 0.918, -0.708), 0.0105),
    "mouth": {"y": 0.8635, "back": -0.705, "thick": 0.0040, "drop": 0.07},
    "tongue": ((0, 0.852, -0.765), 0.015),
    "teeth": {"up": (0.0135, 0.866, -0.820), "long": 0.019, "wide": 0.0042, "bow": 0.002},
    "box": ([-0.26, -0.02, -0.50], [0.26, 0.96, 0.74]),
    "face": ([-0.16, 0.60, -0.90], [0.16, 1.10, -0.49]),
    "muzzle": (-0.70, -0.76),
    "skull": (-0.58, -0.70),
    "belly": (0.585, 0.53),
}

CAT = {
    "bones": {
        "pelvis": (None, (0, 0.86, 0.40)),
        "spine": ("pelvis", (0, 0.88, 0.10)),
        "chest": ("spine", (0, 0.90, -0.20)),
        "neck1": ("chest", (0, 0.91, -0.44)),
        "neck2": ("neck1", (0, 0.985, -0.59)),
        "head": ("neck2", (0, 1.045, -0.72)),
        "jaw": ("head", (0, 1.000, -0.765)),
        "ear_l": ("head", (-0.072, 1.125, -0.735)),
        "ear_r": ("head", (0.072, 1.125, -0.735)),
        "tail": ("pelvis", (0, 0.87, 0.56)),
    },
    "legs": {
        "fore1": ("chest", (0.125, 0.745, -0.415)),
        "fore2": ("fore1", (0.145, 0.53, -0.265)),
        "fore3": ("fore2", (0.130, 0.185, -0.325)),
        "fore4": ("fore3", (0.130, 0.068, -0.360)),
        "hind1": ("pelvis", (0.105, 0.80, 0.395)),
        "hind2": ("hind1", (0.135, 0.505, 0.250)),
        "hind3": ("hind2", (0.118, 0.225, 0.480)),
        "hind4": ("hind3", (0.118, 0.066, 0.420)),
    },
    "body": [
        ("pelvis", (0, 0.81, 0.47), (0, 0.82, 0.28), 0.145, 0.155, 0.84, 0.06),
        ("spine", (0, 0.80, 0.26), (0, 0.79, -0.05), 0.155, 0.180, 0.84, 0.06),
        ("chest", (0, 0.785, -0.06), (0, 0.79, -0.36), 0.190, 0.185, 0.82, 0.06),
        ("chest", (0, 0.92, -0.14), (0, 0.93, -0.42), 0.105, 0.110, 0.90, 0.06),
        ("chest", (0, 0.75, -0.34), (0, 0.81, -0.50), 0.150, 0.125, 0.84, 0.06),
        ("neck1", (0, 0.88, -0.42), (0, 0.965, -0.60), 0.158, 0.130, 0.90, 0.06),
        ("neck2", (0, 0.965, -0.58), (0, 1.02, -0.71), 0.130, 0.108, 0.96, 0.05),
        ("head", (0, 1.050, -0.735), (0, 1.045, -0.815), 0.096, 0.078, 1.12, 0.04),
        ("head", (0, 1.035, -0.815), (0, 1.020, -0.895), 0.066, 0.052, 1.15, 0.03),
        ("head", (0, 1.012, -0.895), (0, 1.006, -0.925), 0.048, 0.041, 1.15, 0.02),
        ("jaw", (0, 0.975, -0.785), (0, 0.962, -0.905), 0.036, 0.027, 1.30, 0.012),
        ("tail", (0, 0.85, 0.54), (0, 0.74, 0.665), 0.040, 0.030, 1.0, 0.035),
        ("tail", (0, 0.74, 0.665), (0, 0.65, 0.695), 0.030, 0.020, 1.0, 0.02),
    ],
    "sides": [
        ("head", (0.052, 1.018, -0.770), (0.036, 1.004, -0.875), 0.058, 0.042, 1.0, 0.03),
        ("fore1", (0.100, 0.86, -0.33), (0.125, 0.67, -0.38), 0.120, 0.105, 0.64, 0.055),
        ("fore1", (0.125, 0.72, -0.40), (0.145, 0.545, -0.275), 0.098, 0.074, 0.78, 0.045),
        ("fore2", (0.145, 0.54, -0.272), (0.132, 0.20, -0.320), 0.072, 0.046, 0.88, 0.035),
        ("fore3", (0.130, 0.195, -0.322), (0.130, 0.07, -0.352), 0.045, 0.040, 1.0, 0.02),
        ("fore4", (0.130, 0.052, -0.355), (0.130, 0.038, -0.415), 0.048, 0.042, 1.18, 0.018),
        ("hind1", (0.095, 0.77, 0.41), (0.130, 0.53, 0.270), 0.145, 0.080, 0.62, 0.055),
        ("hind1", (0.100, 0.69, 0.49), (0.126, 0.53, 0.30), 0.092, 0.068, 0.66, 0.05),
        ("hind2", (0.134, 0.51, 0.258), (0.119, 0.24, 0.470), 0.076, 0.038, 0.80, 0.035),
        ("hind3", (0.118, 0.235, 0.476), (0.118, 0.07, 0.424), 0.039, 0.034, 1.0, 0.018),
        ("hind4", (0.118, 0.048, 0.420), (0.118, 0.035, 0.362), 0.043, 0.038, 1.16, 0.018),
    ],
    "paws": {"fore4": ((0.130, 0.032, -0.432), 0.030, 0.011), "hind4": ((0.118, 0.030, 0.345), 0.027, 0.010)},
    "ear": {"at": (0.078, 1.128, -0.742), "wide": 0.040, "tall": 0.052, "out": 0.45},
    "nose": ((0, 1.026, -0.966), 0.0190),
    "eye": ((0.054, 1.066, -0.868), 0.0125),
    "mouth": {"y": 0.992, "back": -0.815, "thick": 0.0050, "drop": 0.05},
    "tongue": ((0, 0.980, -0.870), 0.022),
    "teeth": {"up": (0.030, 0.992, -0.928), "long": 0.165, "wide": 0.0115, "bow": 0.034},
    "box": ([-0.34, -0.02, -0.615], [0.34, 1.14, 0.78]),
    "face": ([-0.22, 0.68, -1.01], [0.22, 1.24, -0.605]),
    "muzzle": (-0.84, -0.90),
    "skull": (-0.70, -0.82),
    "belly": (0.665, 0.60),
}


def sided(shapes):
    """The shapes of the right side, and their mirror."""
    out = []
    for bone, a, b, *rest in shapes:
        for s, x in (("l", -1), ("r", 1)):
            name = bone if bone == "head" else f"{bone}_{s}"
            out.append((name, (a[0] * x, a[1], a[2]), (b[0] * x, b[1], b[2]), *rest))
    return out


def skeleton(what):
    bones = dict(what["bones"])
    for s, x in (("l", -1), ("r", 1)):
        for name, (parent, at) in what["legs"].items():
            bones[f"{name}_{s}"] = (parent if parent in bones else f"{parent}_{s}", (at[0] * x, at[1], at[2]))
    return bones


def ear(p, x, shape):
    """An upright leaf, hollow in front, on the side of the skull."""
    q = p - np.array(shape["at"]) * [x, 1, 1]
    y = np.clip(q[..., 1] / shape["tall"], -0.5, 1)
    wide = shape["wide"] * np.sqrt(np.clip(1 - np.clip(y, 0, 1) ** 1.7, 0.001, 1))
    side = q[..., 0] * x - shape["out"] * q[..., 1]
    depth = q[..., 2] + 5.0 * side**2 - 0.10 * q[..., 1]
    flat = np.maximum(np.abs(side) - wide, np.abs(depth) - 0.0075)
    return np.maximum(np.maximum(flat, q[..., 1] - shape["tall"]), -q[..., 1] - 0.045)


def mouth(p, shape):
    y = shape["y"] - shape["drop"] * (-p[..., 2] + shape["back"])
    return np.maximum(np.maximum(np.abs(p[..., 1] - y) - shape["thick"], np.abs(p[..., 0]) - 0.09), p[..., 2] - shape["back"])


def bare(what):
    """Eyes, nose, claws, teeth and tongue: bone, points, faces, and what it is."""
    nose, wide = what["nose"]
    tongue, broad = what["tongue"]
    out = [("head", *ball(nose, wide, (1.25, 0.85, 0.8)), SKIN), ("jaw", *ball(tongue, broad, (1.0, 0.35, 3.0)), MOUTH)]
    teeth = what["teeth"]
    for s, x in (("l", -1), ("r", 1)):
        side = np.array([x, 1, 1])
        eye, r = what["eye"]
        out.append(("head", *ball(np.array(eye) * side, r), EYE))
        for bone, (at, half, long) in what["paws"].items():
            for k in range(4):
                tip = np.array([at[0] * x + (k - 1.5) * half * 0.85, at[1], at[2] + 0.006 * abs(k - 1.5)])
                out.append((f"{bone}_{s}", *spike([tip, tip + [0, 0.003, -long], tip + [0, -0.012, -1.6 * long]], 0.0045 + 0.05 * long), CLAW))
        up = np.array(teeth["up"]) * side
        long, bow = teeth["long"], teeth["bow"]
        out.append(("head", *spike([up + [0, 0.012, 0], up + [0, -0.5 * long, -bow], up + [0, -long, 0.35 * bow]], teeth["wide"], 9), TOOTH))
        low = up + np.array([-0.004 * x, -0.016, 0.012])
        out.append(("jaw", *spike([low, low + [0, 0.008, -0.002], low + [0, 0.018, 0]], 0.0040), TOOTH))
        for k in range(4):
            back = up + np.array([0.006 * x + 0.003 * k * x, 0.001 + 0.0015 * k, 0.022 + 0.017 * k])
            out.append(("head", *spike([back, back + [0, -0.005, 0], back + [0, -0.010, 0]], 0.0048), TOOTH))
    return out


def colors(p, n, what, cat):
    _, y, z = p.T
    near, far = what["muzzle"]
    skull = smooth(*what["skull"], z)
    low = smooth(*what["belly"], y) * smooth(0.10, -0.45, n[:, 1]) * smooth(0.30, 0.42, y)
    throat = smooth(0.0, -0.55, n[:, 1]) * smooth(-0.30, -0.40, z) * smooth(0.55, 0.62, y)
    cheek = smooth(near, far, z) * smooth(0.45, -0.1, n[:, 1])
    pale = np.clip(np.maximum(np.maximum(low, throat), cheek), 0, 1)
    legs = smooth(0.42, 0.20, y)
    long = 1 - 0.72 * skull
    long = long * (1 - 0.90 * smooth(near, far, z)) * (1 - 0.70 * legs)
    long = long * (1 - 0.8 * smooth(0.07, 0.03, y))
    ears = np.minimum(ear(p, -1, what["ear"]), ear(p, 1, what["ear"]))
    long = long * (1 - 0.75 * smooth(0.008, 0.0, ears))
    if not cat:
        # A ruff about the neck, and a bushy tail.
        long = long * (1 + 0.55 * smooth(-0.24, -0.38, z) * smooth(-0.62, -0.52, z) * smooth(0.55, 0.68, y))
        long = np.where(z > 0.52, 1.25, long)
    kind = np.zeros(len(p))
    kind[mouth(p, what["mouth"]) < 0.0035] = MOUTH
    kind[(y < 0.012) & (n[:, 1] < -0.4)] = SKIN
    return np.stack([pale, np.where(kind > 0, 0, long) / 1.6, legs, kind], 1)


def main(which, to):
    cat = which == "cat"
    what = CAT if cat else WOLF
    bones = skeleton(what)
    names = list(bones)
    every = [*what["body"], *sided(what["sides"])]
    ears = [lambda p, x=x: ear(p, x, what["ear"]) for x in (-1, 1)]
    meshes = []
    for name, (low, high), step in (("body", what["box"], STEP), ("face", what["face"], FINE)):
        face = name == "face"
        points, faces = beasts.surface(*beasts.union(every, low, high, step, ears if face else (), (lambda p: mouth(p, what["mouth"])) if face else None), step)
        four, share = beasts.weights(points, names, every, {f"ear_{s}": ear(points, x, what["ear"]) - 0.004 for s, x in (("l", -1), ("r", 1))})
        n = normals(points, faces)
        meshes.append((name, points, faces, n, colors(points, n, what, cat), four, share))
    pieces, count = [], 0
    for bone, p, f, kind in bare(what):
        f = outward(p, f)
        pieces.append((p, f + count, normals(p, f), np.tile([0, 0, 0, kind], (len(p), 1)), *beasts.whole(len(p), names.index(bone))))
        count += len(p)
    meshes.append(("bare", *(np.concatenate(k) for k in zip(*pieces))))
    for m in meshes:
        print(f"{which} {m[0]}: {len(m[1])} points, {len(m[2])} triangles")
    out = [(name, p, f, n, {"uv": p[:, [1, 2]], "uv2": np.stack([p[:, 0], 0 * p[:, 0]], 1), "color": color}, four, share) for name, p, f, n, color, four, share in meshes]
    beasts.write(to, "hunters.py", bones, out)


if __name__ == "__main__":
    main(*sys.argv[1:3])
