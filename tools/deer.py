"""Makes deer.glb: the body of a deer with its skeleton, and the antlers of each species.

    python deer.py game/animals/deer.glb

The body is a smooth union of round cones about the bones, meshed by surface nets. Measures are
those of a red deer, 1.2 m at the shoulder, read from anatomical plates and set by eye. The game
colours and scales it for the other species (`game/scripts/deer.gd`). It looks to -Z.
"""

import json
import struct
import sys

import numpy as np

STEP = 0.0125
# Bone: parent and place of its head.
BONES = {
    "pelvis": (None, (0, 1.06, 0.46)),
    "spine": ("pelvis", (0, 1.07, 0.12)),
    "chest": ("spine", (0, 1.05, -0.28)),
    "neck1": ("chest", (0, 1.13, -0.58)),
    "neck2": ("neck1", (0, 1.41, -0.80)),
    "head": ("neck2", (0, 1.69, -0.95)),
    "ear_l": ("head", (-0.05, 1.76, -0.93)),
    "ear_r": ("head", (0.05, 1.76, -0.93)),
    "tail": ("pelvis", (0, 1.07, 0.70)),
}
for side, x in (("l", -1), ("r", 1)):
    BONES |= {
        f"fore1_{side}": ("chest", (0.125 * x, 0.98, -0.47)),
        f"fore2_{side}": (f"fore1_{side}", (0.125 * x, 0.72, -0.36)),
        f"fore3_{side}": (f"fore2_{side}", (0.105 * x, 0.41, -0.40)),
        f"fore4_{side}": (f"fore3_{side}", (0.105 * x, 0.12, -0.40)),
        f"hind1_{side}": ("pelvis", (0.105 * x, 0.97, 0.46)),
        f"hind2_{side}": (f"hind1_{side}", (0.13 * x, 0.72, 0.31)),
        f"hind3_{side}": (f"hind2_{side}", (0.115 * x, 0.50, 0.60)),
        f"hind4_{side}": (f"hind3_{side}", (0.11 * x, 0.12, 0.54)),
    }


def parts():
    """Bone, ends, radii at the ends, and how much narrower than tall it is."""
    out = [
        ("pelvis", (0, 1.00, 0.52), (0, 1.03, 0.28), 0.175, 0.20, 0.82),
        ("pelvis", (0, 1.05, 0.62), (0, 1.09, 0.30), 0.10, 0.12, 0.9),
        ("spine", (0, 0.99, 0.28), (0, 0.98, -0.05), 0.205, 0.225, 0.82),
        ("chest", (0, 0.97, -0.05), (0, 0.96, -0.36), 0.225, 0.225, 0.74),
        ("chest", (0, 1.15, -0.12), (0, 1.16, -0.44), 0.085, 0.10, 0.7),
        ("chest", (0, 0.90, -0.42), (0, 1.04, -0.60), 0.15, 0.13, 0.8),
        ("neck1", (0, 1.07, -0.56), (0, 1.40, -0.79), 0.145, 0.095, 0.72),
        ("neck2", (0, 1.40, -0.79), (0, 1.66, -0.94), 0.093, 0.072, 0.75),
        ("head", (0, 1.685, -0.96), (0, 1.665, -1.05), 0.083, 0.078, 0.82),
        ("head", (0, 1.655, -1.06), (0, 1.575, -1.27), 0.064, 0.036, 0.85),
        ("head", (0, 1.61, -1.04), (0, 1.55, -1.24), 0.040, 0.026, 0.9),
        ("head", (0, 1.578, -1.27), (0, 1.565, -1.292), 0.036, 0.030, 1.0),
        ("tail", (0, 1.06, 0.68), (0, 0.93, 0.745), 0.035, 0.024, 1.0),
    ]
    for s, x in (("l", -1), ("r", 1)):
        out += [
            ("head", (0.050 * x, 1.705, -1.035), (0.052 * x, 1.70, -1.05), 0.020, 0.020, 1.0),
            (f"fore1_{s}", (0.105 * x, 1.06, -0.36), (0.125 * x, 0.80, -0.42), 0.095, 0.085, 0.62),
            (f"fore1_{s}", (0.125 * x, 0.90, -0.46), (0.125 * x, 0.72, -0.36), 0.085, 0.062, 0.72),
            (f"fore2_{s}", (0.125 * x, 0.72, -0.365), (0.106 * x, 0.43, -0.40), 0.056, 0.030, 0.85),
            (f"fore3_{s}", (0.105 * x, 0.425, -0.40), (0.105 * x, 0.395, -0.40), 0.033, 0.030, 0.9),
            (f"fore3_{s}", (0.105 * x, 0.38, -0.40), (0.105 * x, 0.14, -0.40), 0.0225, 0.0205, 1.0),
            (f"fore4_{s}", (0.105 * x, 0.125, -0.40), (0.105 * x, 0.06, -0.425), 0.027, 0.023, 1.0),
            (f"fore4_{s}", (0.105 * x, 0.05, -0.43), (0.105 * x, 0.018, -0.455), 0.028, 0.026, 0.9),
            (f"hind1_{s}", (0.085 * x, 0.98, 0.48), (0.125 * x, 0.74, 0.36), 0.150, 0.092, 0.62),
            (f"hind1_{s}", (0.10 * x, 0.94, 0.60), (0.125 * x, 0.74, 0.42), 0.085, 0.070, 0.7),
            (f"hind2_{s}", (0.13 * x, 0.73, 0.34), (0.118 * x, 0.55, 0.555), 0.075, 0.034, 0.75),
            (f"hind2_{s}", (0.115 * x, 0.62, 0.55), (0.115 * x, 0.51, 0.625), 0.018, 0.020, 1.0),
            (f"hind3_{s}", (0.115 * x, 0.52, 0.600), (0.115 * x, 0.44, 0.590), 0.034, 0.027, 0.85),
            (f"hind3_{s}", (0.115 * x, 0.44, 0.590), (0.11 * x, 0.14, 0.545), 0.0245, 0.0215, 1.0),
            (f"hind4_{s}", (0.11 * x, 0.125, 0.54), (0.11 * x, 0.06, 0.515), 0.028, 0.023, 1.0),
            (f"hind4_{s}", (0.11 * x, 0.05, 0.51), (0.11 * x, 0.018, 0.485), 0.028, 0.026, 0.9),
        ]
    return out


def cone(p, a, b, ra, rb, narrow):
    """Distance to a round cone, narrower along x."""
    a, b = np.array(a, np.float32), np.array(b, np.float32)
    q = p - a
    d = b - a
    t = np.clip((q @ d) / max(float(d @ d), 1e-9), 0, 1)
    off = q - t[..., None] * d
    off[..., 0] /= narrow
    return np.linalg.norm(off, axis=-1) - (ra + (rb - ra) * t)


def ear(p, x):
    """A leaf that stands out to the side, cupped forwards."""
    a, b = np.array([0.055 * x, 1.75, -0.94]), np.array([0.20 * x, 1.86, -0.90])
    d = (b - a) / np.linalg.norm(b - a)
    q = p - a
    t = (q @ d) / np.linalg.norm(b - a)
    wide = np.cross(d, [0, 0, 1.0])
    wide /= np.linalg.norm(wide)
    w, h = q @ wide, q @ np.cross(d, wide)
    s = np.clip(t, 0, 1)
    r = 0.043 * np.sqrt(np.maximum(np.sin(np.pi * s**0.75), 0)) * (1 - 0.25 * s) + 0.004
    off = np.sqrt(w**2 + (3.2 * (h - 4.0 * w**2)) ** 2) - r
    return np.maximum(off, np.maximum(-t, t - 1) * 0.18)


def surface(field, low):
    """Surface nets: vertices, triangles facing out."""
    inside = field < 0
    n = np.array(field.shape)
    corners = np.array([[i, j, k] for i in (0, 1) for j in (0, 1) for k in (0, 1)])
    cube = np.stack([inside[c[0] : n[0] - 1 + c[0], c[1] : n[1] - 1 + c[1], c[2] : n[2] - 1 + c[2]] for c in corners])
    mixed = cube.any(0) & ~cube.all(0)
    cells = np.argwhere(mixed)
    index = np.full(mixed.shape, -1)
    index[mixed] = np.arange(len(cells))
    value = np.stack([field[tuple((cells + c).T)] for c in corners], 1)
    total, count = np.zeros((len(cells), 3)), np.zeros(len(cells))
    for a in range(8):
        for b in range(a + 1, 8):
            if np.abs(corners[a] - corners[b]).sum() != 1:
                continue
            crossed = (value[:, a] < 0) != (value[:, b] < 0)
            t = value[crossed, a] / (value[crossed, a] - value[crossed, b])
            total[crossed] += corners[a] + t[:, None] * (corners[b] - corners[a])
            count[crossed] += 1
    points = low + STEP * (cells + total / count[:, None])
    faces = []
    for axis in range(3):
        u, v = (axis + 1) % 3, (axis + 2) % 3
        first, second = [slice(1, -1)] * 3, [slice(1, -1)] * 3
        first[axis], second[axis] = slice(0, -1), slice(1, None)
        crossed = inside[tuple(first)] != inside[tuple(second)]
        at = np.argwhere(crossed) + 1
        at[:, axis] -= 1
        out = inside[tuple(at.T)]
        du, dv = np.eye(3, dtype=int)[u], np.eye(3, dtype=int)[v]
        q = [index[tuple((at - du * i - dv * j).T)] for i, j in ((0, 0), (1, 0), (1, 1), (0, 1))]
        quad = np.stack(q, 1)
        quad[~out] = quad[~out][:, ::-1]
        faces += [quad[:, [0, 1, 2]], quad[:, [0, 2, 3]]]
    return points, np.concatenate(faces)


def normals(points, faces):
    out = np.zeros_like(points)
    p = points[faces]
    n = np.cross(p[:, 1] - p[:, 0], p[:, 2] - p[:, 0])
    for k in range(3):
        np.add.at(out, faces[:, k], n)
    return out / np.maximum(np.linalg.norm(out, axis=1, keepdims=True), 1e-12)


def body():
    low, high = np.array([-0.36, -0.05, -1.42]), np.array([0.36, 1.95, 0.88])
    axes = [np.arange(low[k], high[k], STEP, dtype=np.float32) for k in range(3)]
    grid = np.stack(np.meshgrid(*axes, indexing="ij"), -1)
    every = parts()
    field = np.full(grid.shape[:3], 1.0, np.float32)
    for bone, a, b, ra, rb, narrow in every:
        soft = 0.012 if bone[-3:-2] in "34" or (ra < 0.03) else 0.045
        ends = np.array([a, b])
        reach = max(ra, rb) + 0.16
        box = tuple(slice(*np.clip(((ends[:, k].min() - reach - low[k]) / STEP, (ends[:, k].max() + reach - low[k]) / STEP), 0, len(axes[k])).astype(int)) for k in range(3))
        d = cone(grid[box], a, b, ra, rb, narrow)
        f = field[box]
        h = np.clip(0.5 + 0.5 * (f - d) / soft, 0, 1)
        field[box] = f + (d - f) * h - soft * h * (1 - h)
    for x in (-1, 1):
        field = np.minimum(field, ear(grid, x))
    points, faces = surface(field, low)
    # The part of the body closest to a point moves it; those almost as close help.
    names = list(BONES)
    near = np.full((len(points), len(names)), 9.0)
    for bone, a, b, ra, rb, narrow in every:
        k = names.index(bone)
        near[:, k] = np.minimum(near[:, k], cone(points, a, b, ra, rb, narrow))
    for x, bone in ((-1, "ear_l"), (1, "ear_r")):
        near[:, names.index(bone)] = ear(points, x) - 0.01
    weight = np.exp(-(((near - near.min(1, keepdims=True)) / 0.035) ** 2))
    four = np.argsort(-weight, axis=1)[:, :4]
    share = np.take_along_axis(weight, four, 1)
    share /= share.sum(1, keepdims=True)
    return points, faces, normals(points, faces), four, share


def smooth(a, b, v):
    t = np.clip((v - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def regions(p, n):
    """Belly and insides, neck, rump, and what is dark and bare: nose, eyes, hooves."""
    x, y, z = p.T
    belly = smooth(-0.35, -0.85, n[:, 1]) * smooth(0.5, 0.62, y) * smooth(0.7, 0.4, np.abs(z))
    inner = smooth(0.4, 0.8, -np.sign(x) * n[:, 0]) * smooth(0.95, 0.75, y) * smooth(0.35, 0.55, y)
    throat = smooth(0.1, 0.6, -n[:, 1]) * smooth(1.45, 1.55, y)
    neck = smooth(-0.50, -0.66, z + 0.35 * (y - 1.1)) * smooth(0.85, 1.0, y) * smooth(1.72, 1.55, y)
    rump = smooth(0.58, 0.68, z) * smooth(0.72, 0.84, y) * smooth(0.17, 0.10, np.abs(x)) * smooth(0.1, 0.5, n[:, 2])
    nose = smooth(-1.262, -1.28, z)
    eye = smooth(0.026, 0.021, np.linalg.norm(p - np.stack([np.sign(x) * 0.058, 0 * y + 1.703, 0 * z - 1.043], 1), axis=1))
    hoof = smooth(0.058, 0.050, y)
    return np.stack([np.maximum.reduce([belly, inner, throat * 0.7]), neck, rump, np.maximum.reduce([nose, eye, hoof])], 1)


def tube(points, radii, sides=9, flat=None):
    """A curved horn through some points; `flat` widens it into a palm along that direction."""
    points = np.array(points, float)
    t = np.linspace(0, len(points) - 1, (len(points) - 1) * 5 + 1)
    line = np.stack([np.interp(t, range(len(points)), points[:, k]) for k in range(3)], 1)
    for _ in range(4):
        line[1:-1] = (line[:-2] + 2 * line[1:-1] + line[2:]) / 4
    thick = np.interp(t, range(len(radii)), radii)
    along = np.gradient(line, axis=0)
    along /= np.linalg.norm(along, axis=1, keepdims=True)
    side = np.cross(along, [0.31, 0.2, 0.93])
    side /= np.linalg.norm(side, axis=1, keepdims=True)
    up = np.cross(along, side)
    a = np.linspace(0, 2 * np.pi, sides, endpoint=False)
    ring = np.cos(a)[None, :, None] * side[:, None] + np.sin(a)[None, :, None] * up[:, None]
    ring *= (1 + 0.10 * np.sin(3 * a + 9 * t[:, None]))[..., None]
    if flat is not None:
        way, wide = np.array(flat[0], float), np.interp(t, range(len(flat[1])), flat[1])
        way /= np.linalg.norm(way)
        ring += (ring @ way)[..., None] * way * wide[:, None, None]
    p = (line[:, None] + ring * thick[:, None, None]).reshape(-1, 3)
    p = np.concatenate([p, line[-1:] + along[-1:] * thick[-1]])
    f = []
    for i in range(len(line) - 1):
        for k in range(sides):
            q = [i * sides + k, i * sides + (k + 1) % sides, (i + 1) * sides + (k + 1) % sides, (i + 1) * sides + k]
            f += [[q[0], q[1], q[2]], [q[0], q[2], q[3]]]
    last = (len(line) - 1) * sides
    f += [[last + k, last + (k + 1) % sides, len(p) - 1] for k in range(sides)]
    return p, np.array(f)


# Beam and tines of the right antler, from its root on the skull, in meters.
ANTLERS = {
    "red": [
        ([(0, 0, 0), (0.09, 0.16, 0.12), (0.22, 0.36, 0.20), (0.30, 0.60, 0.16), (0.27, 0.80, 0.06)], [0.021, 0.018, 0.016, 0.013, 0.004]),
        ([(0.015, 0.02, 0), (0.05, 0.05, -0.12), (0.09, 0.14, -0.24)], [0.013, 0.011, 0.003]),
        ([(0.04, 0.09, 0.06), (0.10, 0.13, -0.05), (0.15, 0.22, -0.15)], [0.012, 0.010, 0.003]),
        ([(0.20, 0.34, 0.19), (0.26, 0.39, 0.06), (0.30, 0.49, -0.04)], [0.013, 0.010, 0.003]),
        ([(0.30, 0.62, 0.15), (0.38, 0.72, 0.14), (0.42, 0.84, 0.12)], [0.012, 0.009, 0.003]),
        ([(0.29, 0.66, 0.14), (0.31, 0.78, 0.22), (0.32, 0.88, 0.27)], [0.011, 0.008, 0.003]),
    ],
    "roe": [
        ([(0, 0, 0), (0.02, 0.12, 0.01), (0.05, 0.25, 0.02), (0.07, 0.38, -0.01)], [0.020, 0.016, 0.012, 0.004]),
        ([(0.04, 0.20, 0.02), (0.06, 0.26, -0.05), (0.07, 0.33, -0.10)], [0.012, 0.009, 0.003]),
        ([(0.055, 0.28, 0.02), (0.07, 0.34, 0.07), (0.08, 0.40, 0.11)], [0.010, 0.008, 0.003]),
    ],
    "reindeer": [
        ([(0, 0, 0), (0.08, 0.14, 0.20), (0.24, 0.40, 0.36), (0.36, 0.72, 0.30), (0.33, 0.98, 0.08)], [0.018, 0.016, 0.015, 0.013, 0.004], ((0, 0.3, 1), [0, 0, 0.3, 1.6, 0])),
        ([(0.01, 0.02, 0), (0.0, 0.06, -0.14), (-0.02, 0.13, -0.27)], [0.012, 0.012, 0.004], ((0, 1, 0.4), [0, 1.8, 2.5])),
        ([(0.05, 0.09, 0.13), (0.13, 0.20, 0.0), (0.17, 0.33, -0.14)], [0.012, 0.011, 0.003]),
        ([(0.24, 0.40, 0.36), (0.26, 0.46, 0.46), (0.26, 0.54, 0.52)], [0.010, 0.008, 0.003]),
        ([(0.36, 0.72, 0.30), (0.42, 0.88, 0.32), (0.43, 1.00, 0.30)], [0.011, 0.009, 0.003]),
        ([(0.36, 0.80, 0.24), (0.41, 0.96, 0.18), (0.40, 1.08, 0.13)], [0.010, 0.008, 0.003]),
    ],
    "fallow": [
        ([(0, 0, 0), (0.09, 0.15, 0.12), (0.22, 0.32, 0.20), (0.33, 0.54, 0.17), (0.38, 0.80, 0.10)], [0.018, 0.016, 0.015, 0.017, 0.012], ((0, -0.35, 1), [0, 0, 0.5, 5.0, 3.0])),
        ([(0.015, 0.02, 0), (0.04, 0.06, -0.11), (0.07, 0.15, -0.20)], [0.012, 0.010, 0.003]),
        ([(0.14, 0.22, 0.16), (0.19, 0.27, 0.05), (0.22, 0.36, -0.03)], [0.012, 0.009, 0.003]),
        ([(0.33, 0.52, 0.22), (0.36, 0.58, 0.31), (0.37, 0.64, 0.36)], [0.012, 0.009, 0.003]),
        ([(0.36, 0.66, 0.20), (0.39, 0.74, 0.29), (0.40, 0.82, 0.33)], [0.011, 0.009, 0.003]),
        ([(0.38, 0.78, 0.13), (0.41, 0.88, 0.19), (0.42, 0.95, 0.22)], [0.010, 0.008, 0.003]),
    ],
    "white_tailed": [
        ([(0, 0, 0), (0.10, 0.12, 0.08), (0.23, 0.24, 0.04), (0.28, 0.34, -0.12), (0.22, 0.40, -0.26)], [0.018, 0.015, 0.013, 0.011, 0.004]),
        ([(0.03, 0.04, 0.02), (0.05, 0.12, 0.0), (0.05, 0.20, -0.03)], [0.010, 0.008, 0.003]),
        ([(0.18, 0.19, 0.06), (0.20, 0.33, 0.06), (0.19, 0.46, 0.04)], [0.011, 0.009, 0.003]),
        ([(0.27, 0.30, -0.05), (0.28, 0.42, -0.05), (0.26, 0.52, -0.07)], [0.010, 0.008, 0.003]),
    ],
}


def antlers(kind):
    points, faces = [], []
    count = 0
    for tine in ANTLERS[kind]:
        p, f = tube(*tine[:2], flat=tine[2] if len(tine) > 2 else None)
        p = p + [0.032, 1.745, -0.955]
        for mirror in (False, True):
            points.append(p * [-1, 1, 1] if mirror else p)
            faces.append((f[:, ::-1] if mirror else f) + count)
            count += len(p)
    p, f = np.concatenate(points), np.concatenate(faces)
    return p, f, normals(p, f)


class Glb:
    def __init__(self):
        self.data, self.views, self.accessors = b"", [], []

    def add(self, values, kind, target=None):
        code = {"f": 5126, "I": 5125, "B": 5121}[values.dtype.char if values.dtype.char != "L" else "I"]
        self.data += b"\0" * (-len(self.data) % 4)
        self.views.append({"buffer": 0, "byteOffset": len(self.data), "byteLength": values.nbytes} | ({"target": target} if target else {}))
        self.data += values.tobytes()
        out = {"bufferView": len(self.views) - 1, "componentType": code, "count": len(values), "type": kind}
        if kind == "VEC3":
            out |= {"min": values.min(0).tolist(), "max": values.max(0).tolist()}
        self.accessors.append(out)
        return len(self.accessors) - 1


def main(to):
    glb = Glb()
    names = list(BONES)
    nodes = []
    for name, (parent, at) in BONES.items():
        start = BONES[parent][1] if parent else (0, 0, 0)
        node = {"name": name, "translation": [round(a - b, 5) for a, b in zip(at, start)]}
        below = [names.index(c) for c, (p, _) in BONES.items() if p == name]
        nodes.append(node | ({"children": below} if below else {}))
    p, f, n, joint, share = body()
    print(f"body: {len(p)} points, {len(f)} triangles")
    f4, u4 = np.float32, np.uint32
    inverse = np.tile(np.eye(4, dtype=f4), (len(names), 1, 1))
    inverse[:, 3, :3] = [-np.array(BONES[b][1]) for b in names]
    body_mesh = {"attributes": {
        "POSITION": glb.add(p.astype(f4), "VEC3", 34962), "NORMAL": glb.add(n.astype(f4), "VEC3", 34962),
        # Where the point is at rest, for the grain of the coat.
        "TEXCOORD_0": glb.add(p[:, [1, 2]].astype(f4), "VEC2", 34962),
        "TEXCOORD_1": glb.add(np.stack([p[:, 0], 0 * p[:, 0]], 1).astype(f4), "VEC2", 34962),
        "COLOR_0": glb.add(regions(p, n).astype(f4), "VEC4", 34962),
        "JOINTS_0": glb.add(joint.astype(np.uint8), "VEC4", 34962), "WEIGHTS_0": glb.add(share.astype(f4), "VEC4", 34962),
    }, "indices": glb.add(f.astype(u4).ravel(), "SCALAR", 34963)}
    meshes = [{"name": "body", "primitives": [body_mesh]}]
    skin = {"joints": list(range(len(names))), "skeleton": 0, "inverseBindMatrices": glb.add(inverse.reshape(-1, 16), "MAT4")}
    nodes.append({"name": "body", "mesh": 0, "skin": 0})
    roots = [0, len(nodes) - 1]
    for kind in ANTLERS:
        p, f, n = antlers(kind)
        four = np.zeros((len(p), 4), np.uint8)
        four[:, 0] = names.index("head")
        whole = np.zeros((len(p), 4), f4)
        whole[:, 0] = 1
        meshes.append({"name": kind, "primitives": [{"attributes": {
            "POSITION": glb.add(p.astype(f4), "VEC3", 34962), "NORMAL": glb.add(n.astype(f4), "VEC3", 34962),
            "TEXCOORD_0": glb.add(p[:, [1, 2]].astype(f4), "VEC2", 34962),
            "JOINTS_0": glb.add(four, "VEC4", 34962), "WEIGHTS_0": glb.add(whole, "VEC4", 34962),
        }, "indices": glb.add(f.astype(u4).ravel(), "SCALAR", 34963)}]})
        nodes.append({"name": kind, "mesh": len(meshes) - 1, "skin": 0})
        roots.append(len(nodes) - 1)
        print(f"{kind}: {len(f)} triangles")
    head = json.dumps({
        "asset": {"version": "2.0", "generator": "embrume tools/deer.py"}, "scene": 0, "scenes": [{"nodes": roots}], "nodes": nodes,
        "meshes": meshes, "skins": [skin], "accessors": glb.accessors, "bufferViews": glb.views, "buffers": [{"byteLength": len(glb.data)}],
    }, separators=(",", ":")).encode()
    head += b" " * (-len(head) % 4)
    data = glb.data + b"\0" * (-len(glb.data) % 4)
    with open(to, "wb") as out:
        out.write(struct.pack("<4sIIII", b"glTF", 2, 28 + len(head) + len(data), len(head), 0x4E4F534A) + head)
        out.write(struct.pack("<II", len(data), 0x004E4942) + data)


if __name__ == "__main__":
    main(sys.argv[1])
