"""Makes the two castaways, man.glb and woman.glb: body, trekking clothes, pack, movements.

    python character.py MAKEHUMAN PACKS ANIMATIONS game/characters

MAKEHUMAN is a clone of github.com/makehumancommunity/makehuman (its data are CC0). PACKS holds
asset packs of static.makehumancommunity.org/assets/assetpacks.html, each unpacked in a
folder of its name: makehuman_system_assets_cc0, pants01_cc0, pants02_ccby, shoes03_ccby,
suits03_cc-by. ANIMATIONS holds the Universal Animation Libraries 1 and 2 (standard) of
quaternius.com. README.md names the authors and the licences.
"""

import io
import json
import struct
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

FINGERS = {"thumb": 1, "index": 2, "middle": 3, "ring": 4, "pinky": 5}
# Bone: parent, bones of MakeHuman that it takes over (the first gives its place).
BONES = {
    "pelvis": (None, ["root", "pelvis"]),
    "spine_01": ("pelvis", ["spine05", "spine04"]),
    "spine_02": ("spine_01", ["spine03", "spine02", "breast"]),
    "spine_03": ("spine_02", ["spine01"]),
    "neck_01": ("spine_03", ["neck01", "neck02", "neck03"]),
    "head": ("neck_01", ["head"]),
}
for s in "LR":
    e = "_" + s.lower()
    BONES |= {
        "clavicle" + e: ("spine_03", [f"clavicle.{s}", f"shoulder01.{s}"]),
        "upperarm" + e: ("clavicle" + e, [f"upperarm01.{s}", f"upperarm02.{s}"]),
        "lowerarm" + e: ("upperarm" + e, [f"lowerarm01.{s}", f"lowerarm02.{s}"]),
        "hand" + e: ("lowerarm" + e, [f"wrist.{s}"] + [f"metacarpal{k}.{s}" for k in range(1, 5)]),
        "thigh" + e: ("pelvis", [f"upperleg01.{s}", f"upperleg02.{s}", f"pelvis.{s}"]),
        "calf" + e: ("thigh" + e, [f"lowerleg01.{s}", f"lowerleg02.{s}"]),
        "foot" + e: ("calf" + e, [f"foot.{s}"]),
        "ball" + e: ("foot" + e, [f"toe{t}-1.{s}" for t in (2, 1, 3, 4, 5)]),
    }
    for finger, n in FINGERS.items():
        for k in (1, 2, 3):
            BONES[f"{finger}_0{k}{e}"] = (f"{finger}_0{k - 1}{e}" if k > 1 else "hand" + e, [f"finger{n}-{k}.{s}"])
NAMES = list(BONES)
PARENTS = [NAMES.index(p) if p else -1 for p, _ in BONES.values()]

# Movement of the game: that of the libraries.
MOVES = {
    "idle": "Idle_Loop", "walk": "Walk_Loop", "run": "Jog_Fwd_Loop", "sprint": "Sprint_Loop",
    "fall": "Jump_Loop", "swim": "Swim_Fwd_Loop", "float": "Swim_Idle_Loop", "sit": "Sitting_Idle_Loop",
    "take": "PickUp_Table", "chop": "TreeChopping_Loop", "eat": "Consume",
}

STRIDE = 1.4

SYSTEM = "makehuman_system_assets_cc0/"
PEOPLE = {
    "man": {
        "shape": {
            "caucasian-male-young": 1.0, "universal-male-young-averagemuscle-averageweight": 0.65,
            "universal-male-young-maxmuscle-averageweight": 0.35,
            "height/male-young-averagemuscle-averageweight-maxheight": 0.12,
            "proportions/male-young-averagemuscle-averageweight-idealproportions": 0.5,
        },
        "skin": SYSTEM + "skins/young_caucasian_male/young_lightskinned_male_diffuse.png",
        "eyes": "brown", "hair": SYSTEM + "hair/short02", "brows": "eyebrow001",
        "jacket": ("suits03_cc-by/clothes/elvs_emt_uniform_jacket_male", (80, 84, 58), (52, 53, 50)),
        "trousers": ("pants01_cc0/clothes/cortu_cargo_pants", (136, 117, 88)),
        "boots": ("shoes03_ccby/clothes/mindfront_shoes_biker_boots_male", (92, 62, 40)),
        "pack": ((0.16, 0.10, 0.045), (0.035, 0.034, 0.03), (0.05, 0.075, 0.09)),
    },
    "woman": {
        "shape": {
            "caucasian-female-young": 1.0, "universal-female-young-averagemuscle-averageweight": 0.8,
            "universal-female-young-maxmuscle-averageweight": 0.2,
            "height/female-young-averagemuscle-averageweight-maxheight": 0.12,
            "proportions/female-young-averagemuscle-averageweight-idealproportions": 0.5,
        },
        "skin": SYSTEM + "skins/young_caucasian_female/young_lightskinned_female_diffuse.png",
        "eyes": "green", "hair": SYSTEM + "hair/ponytail01", "brows": "eyebrow002",
        "jacket": ("suits03_cc-by/clothes/elvs_emt_uniform_jacket_female", (140, 70, 42), (48, 52, 56)),
        "trousers": ("pants02_ccby/clothes/mindfront_male_trousers_2", (86, 84, 74)),
        "boots": ("shoes03_ccby/clothes/mindfront_shoes_biker_boots_female", (84, 58, 40)),
        "pack": ((0.05, 0.085, 0.10), (0.035, 0.034, 0.03), (0.17, 0.12, 0.05)),
    },
}


def read_obj(path):
    """Points, texture places, and the faces of each group as (points, places)."""
    v, vt, groups, faces = [], [], {}, []
    for line in open(path, encoding="utf8", errors="replace"):
        p = line.split()
        if not p:
            continue
        if p[0] == "v":
            v.append([float(x) for x in p[1:4]])
        elif p[0] == "vt":
            vt.append([float(x) for x in p[1:3]])
        elif p[0] == "g":
            faces = groups.setdefault(p[1] if len(p) > 1 else "", [])
        elif p[0] == "f":
            c = [(q.split("/") + ["1"])[:2] for q in p[1:]]
            face = ([int(a) - 1 for a, _ in c], [int(b or 1) - 1 for _, b in c])
            if not groups:
                groups[""] = faces
            faces.append(face)
    return np.array(v), np.array(vt or [[0, 0]]), groups


def fit(folder, base, weights):
    """A piece of clothing or hair on the shaped body: its points, places, faces and weights."""
    clothes = next(Path(folder).glob("*.mhclo"))
    scale, rows, obj, reading = np.ones(3), [], None, False
    for line in open(clothes, encoding="utf8", errors="replace"):
        p = line.split()
        if not p or p[0].startswith("#"):
            continue
        if p[0] in ("x_scale", "y_scale", "z_scale"):
            axis = "xyz".index(p[0][0])
            scale[axis] = abs(base[int(p[1]), axis] - base[int(p[2]), axis]) / float(p[3])
        elif p[0] == "obj_file":
            obj = clothes.parent / p[1]
        elif p[0] == "verts":
            reading = True
        elif reading:
            if p[0] == "material":
                continue
            if not p[0].isdigit():
                break
            rows.append(([int(p[0])] * 3 + [1, 0, 0] + [0] * 3) if len(p) == 1 else [float(x) for x in p[:9]])
    rows = np.array(rows, float)
    refs, share, offset = rows[:, :3].astype(int), rows[:, 3:6], rows[:, 6:9]
    at = np.einsum("ij,ijk->ik", share, base[refs]) + offset * scale
    w = np.maximum(np.einsum("ij,ijk->ik", share, weights[refs]), 0)
    v, vt, groups = read_obj(obj)
    assert len(v) == len(at), clothes
    return at, vt, [f for g in groups.values() for f in g], w / w.sum(1, keepdims=True)


def primitive(v, vt, faces, w, name, image, normal=None, rough=0.9, alpha=False, color=None):
    """Triangles with one vertex per point and place, normals, and a shade in the hollows."""
    tri = np.array([[(a[0], b[0]), (a[k], b[k]), (a[k + 1], b[k + 1])] for a, b in faces for k in range(1, len(a) - 1)])
    p = tri[..., 0]
    cross = np.cross(v[p[:, 1]] - v[p[:, 0]], v[p[:, 2]] - v[p[:, 0]])
    n = np.zeros_like(v)
    for k in range(3):
        np.add.at(n, p[:, k], cross)
    n /= np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-12)
    if color is None:
        around, count, size = np.zeros_like(v), np.zeros(len(v)), np.zeros(len(v))
        for k in range(3):
            for m in (1, 2):
                edge = v[p[:, (k + m) % 3]] - v[p[:, k]]
                np.add.at(around, p[:, k], edge)
                np.add.at(count, p[:, k], 1)
                np.add.at(size, p[:, k], np.linalg.norm(edge, axis=1))
        hollow = np.einsum("ij,ij->i", around, n) / np.maximum(size, 1e-9)
        color = np.repeat(np.clip(1 - 1.6 * hollow, 0.5, 1.12)[:, None], 3, 1) if not alpha else np.ones((len(v), 3))
    pairs, index = np.unique(tri.reshape(-1, 2), axis=0, return_inverse=True)
    uv = vt[pairs[:, 1]] * [1, -1] + [0, 1]
    return {"v": v[pairs[:, 0]], "n": n[pairs[:, 0]], "uv": uv, "w": w[pairs[:, 0]], "c": color[pairs[:, 0]],
            "i": index.reshape(-1), "name": name, "image": image, "normal": normal, "rough": rough, "alpha": alpha}


def shades(path, color, size=1024, below=80):
    """Dark cloth or leather dyed: what is lighter than `below`, such as fur, keeps its colour."""
    a = np.asarray(Image.open(path).convert("RGBA").resize((size, size), Image.LANCZOS)).astype(float)
    light = a[..., :3].mean(-1)
    paper = (a[..., 3] < 250) | ((a[..., 0] > 190) & (a[..., 2] < 60))
    dark = (light < below) & ~paper
    out = a[..., :3].copy()
    relief = (light / np.median(light[dark])) ** 0.8
    out[dark] = np.clip(np.array(color) * relief[dark][:, None], 0, 255)
    out[paper] = color
    return Image.fromarray(out.astype(np.uint8))


def shell(path, main, second):
    """The colours of the rescue jacket changed to those of a plain outdoor one, badge included."""
    a = np.asarray(Image.open(path).convert("RGB").resize((1024, 1024), Image.LANCZOS)).astype(float)
    light = a.mean(-1)
    y, x = np.mgrid[0:1024, 0:1024] / 1024.0
    out = np.repeat((light * 0.12 + 14)[..., None], 3, -1)
    red = (a[..., 0] > 120) & (a[..., 1] < 110)
    cloth = (x > 0.58) & (y > 0.2) & (y < 0.585)
    out[cloth] = np.array(second) * (light[cloth] / 128)[:, None]
    out[red | ((x > 0.565) & (y >= 0.585))] = main
    band = (y > 0.1) & (y < 0.16) & (x > 0.52)
    out[band] = np.array(main) * 0.55
    grain = np.random.default_rng(3).normal(1, 0.035, out.shape[:2])[..., None]
    return Image.fromarray(np.clip(out * grain, 0, 255).astype(np.uint8))


def skin(path, vt, faces, size=2048):
    """The skin where it shows; the rest of the picture, under the clothes, is one flat colour."""
    picture = Image.open(path).convert("RGB").resize((size, size))
    mask = Image.new("L", (size, size))
    pen = ImageDraw.Draw(mask)
    for _, b in faces:
        pen.polygon([(vt[k][0] * size, (1 - vt[k][1]) * size) for k in b], fill=255)
    mask = mask.filter(ImageFilter.MaxFilter(17))
    plain = Image.new("RGB", (size, size), tuple(int(c) for c in np.median(np.asarray(picture)[np.asarray(mask) > 0], 0)))
    # The pictures are lit already: brought down to about the reflectance of skin.
    return Image.composite(picture, plain, mask).point(lambda c: int(c * 0.86))


def rounded(center, half, power=5.0, n=12):
    """A box with round edges, as points and quads."""
    v, f = [], []
    for axis in range(3):
        for side in (-1, 1):
            start = len(v)
            for i in range(n + 1):
                for j in range(n + 1):
                    p = np.zeros(3)
                    p[axis], p[(axis + 1) % 3], p[(axis + 2) % 3] = side, 2 * i / n - 1, 2 * j / n - 1
                    v.append(p / (np.abs(p) ** power).sum() ** (1 / power) * half + center)
            for i in range(n):
                for j in range(n):
                    a = start + i * (n + 1) + j
                    q = [a, a + n + 1, a + n + 2, a + 1]
                    f.append(q if side > 0 else q[::-1])
    return np.array(v), f


def strap(path, out, wide, thick):
    """A flat band along points, with the outward direction at each."""
    v, f = [], []
    along = np.gradient(path, axis=0)
    side = np.cross(along, out)
    side /= np.linalg.norm(side, axis=1, keepdims=True)
    for p, o, s in zip(path, out, side):
        v += [p - s * wide, p - s * wide * 0.9 + o * thick, p + s * wide * 0.9 + o * thick, p + s * wide]
    for k in range(len(path) - 1):
        for j in range(3):
            a = 4 * k + j
            f.append([a, a + 1, a + 5, a + 4])
    return np.array(v), f


def ring(points):
    """The convex outline of points of a plane, in order."""
    points = sorted(map(tuple, points))
    def half(ps):
        h = []
        for p in ps:
            while len(h) > 1 and (h[-1][0] - h[-2][0]) * (p[1] - h[-2][1]) - (h[-1][1] - h[-2][1]) * (p[0] - h[-2][0]) <= 0:
                h.pop()
            h.append(p)
        return h[:-1]
    return np.array(half(points) + half(points[::-1]))


def backpack(coat, coat_w, joints, colors):
    """A pack on the back with its lid, pockets, bedroll and two straps drawn over the jacket."""
    main, dark, roll = (np.array(c) for c in colors)
    at = dict(zip(NAMES, joints))
    chest, top = at["spine_03"], at["clavicle_l"][1]
    low = top - 0.40
    torso = coat[(np.abs(coat[:, 0]) < 0.14) & (coat[:, 1] > low) & (coat[:, 1] < top)]
    back = np.percentile(torso[:, 2], 2)
    middle = np.array([0, (low + top) / 2 + 0.01, back - 0.075])
    parts = [
        (*rounded(middle, np.array([0.145, 0.225, 0.085])), main),
        (*rounded(middle + [0, 0.215, -0.005], np.array([0.15, 0.05, 0.10])), main * 0.8),
        (*rounded(middle + [0, -0.07, -0.085], np.array([0.105, 0.115, 0.035])), main * 0.9),
        (*rounded(middle + [0.155, -0.10, 0], np.array([0.03, 0.10, 0.055])), dark),
        (*rounded(middle + [-0.155, -0.10, 0], np.array([0.03, 0.10, 0.055])), dark),
    ]
    turn = np.linspace(0, 2 * np.pi, 20, endpoint=False)
    v = [[x, middle[1] - 0.275 + r * np.cos(a), middle[2] + 0.005 + r * np.sin(a)] for x, r in ((-0.2, 0.03), (-0.2, 0.062), (0.2, 0.062), (0.2, 0.03)) for a in turn]
    f = [[20 * k + j, 20 * k + (j + 1) % 20, 20 * k + 20 + (j + 1) % 20, 20 * k + 20 + j] for k in range(3) for j in range(20)]
    parts.append((np.array(v), f, roll))
    for x in (-0.07, 0.07):
        for z, high in ((-0.088, 0.13),):
            band = np.array([[x, middle[1] + t * 0.19, middle[2] - 0.125 - 0.004 * np.cos(t * 3)] for t in np.linspace(-1, 1, 8)])
            parts.append((*strap(band, np.tile([0, 0, -1.0], (8, 1)), 0.011, 0.004), dark))
        hoop = np.array([[x, middle[1] - 0.275 + 0.066 * np.cos(a), middle[2] + 0.005 + 0.066 * np.sin(a)] for a in np.linspace(0, 2 * np.pi, 21)])
        parts.append((*strap(hoop, hoop - [x, middle[1] - 0.275, middle[2] + 0.005], 0.012, 0.05), dark))
    points, faces, paints, weights = [], [], [], []
    rigid = np.zeros(len(NAMES))
    rigid[NAMES.index("spine_03")] = 1
    start = 0
    for v, f, c in parts:
        points.append(v); faces += [([start + k for k in q], [0] * len(q)) for q in f]
        paints.append(np.tile(c, (len(v), 1))); weights.append(np.tile(rigid, (len(v), 1))); start += len(v)
    for side in (-1, 1):
        # Over the shoulder and down the chest, then under the arm to the foot of the pack.
        x = side * 0.105
        near = coat[(np.abs(coat[:, 0] - x) < 0.03) & (coat[:, 1] > low - 0.02) & (coat[:, 1] < top + 0.12)]
        o = ring(near[:, [2, 1]])
        middle_z = o[:, 0].mean()
        angle = np.arctan2(o[:, 1] - (top - 0.12), o[:, 0] - middle_z)
        order = np.argsort(angle)
        want = np.linspace(np.pi * 0.80, -0.42, 26)
        loop = np.array([np.interp(want, angle[order], o[order, k], period=2 * np.pi) for k in (0, 1)]).T
        over = np.column_stack([x + side * 0.02 * np.linspace(0, 1, 26), loop[:, 1], loop[:, 0]])
        y = over[-1, 1]
        flat = coat[(np.abs(coat[:, 1] - y) < 0.03) & (coat[:, 0] * side > -0.02) & (np.abs(coat[:, 0]) < 0.24) & (coat_w[:, [NAMES.index("upperarm_l"), NAMES.index("upperarm_r"), NAMES.index("lowerarm_l"), NAMES.index("lowerarm_r")]].sum(1) < 0.3)]
        o = ring(flat[:, [2, 0]] * [1, side])
        angle = np.arctan2(o[:, 1], o[:, 0] - middle_z)
        order = np.argsort(angle)
        first = np.arctan2(abs(over[-1, 0]), over[-1, 2] - middle_z)
        want = np.linspace(first, np.pi * 0.86, 18)[1:]
        loop = np.array([np.interp(want, angle[order], o[order, k]) for k in (0, 1)]).T
        under = np.column_stack([side * loop[:, 1], np.linspace(y, middle[1] - 0.17, 18)[1:], loop[:, 0]])
        path = np.vstack([over, under])
        path = np.array([path[max(k - 1, 0):k + 2].mean(0) for k in range(len(path))])
        out = path - np.array([side * 0.05, 0, middle_z])
        out[:26, 1] -= top - 0.12
        out[:26, 0] *= 0.2
        out[26:, 1] = 0
        out /= np.linalg.norm(out, axis=1, keepdims=True)
        v, f = strap(path + out * 0.006, out, 0.024, 0.010)
        near = np.argmin(((v[:, None] - coat[None]) ** 2).sum(-1), 1)
        w = coat_w[near].copy()
        for name in NAMES:
            if name.startswith(("upperarm", "lowerarm", "hand")):
                w[:, NAMES.index(name)] = 0
        w[:, NAMES.index("spine_03")] += 1e-3
        points.append(v); faces += [([start + k for k in q], [0] * 4) for q in f]
        paints.append(np.tile(dark, (len(v), 1))); weights.append(w / w.sum(1, keepdims=True)); start += len(v)
    return np.vstack(points), faces, np.vstack(weights), np.vstack(paints)


# --- Movements -------------------------------------------------------------------------------

def matrix(q):
    x, y, z, w = np.moveaxis(np.asarray(q, float), -1, 0)
    return np.stack([1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w),
                     2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w),
                     2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)], -1).reshape(*x.shape, 3, 3)


def quaternion(m):
    """Unit quaternions of rotation matrices, by the largest eigenvector (Bar-Itzhack 2000)."""
    k = np.zeros((*m.shape[:-2], 4, 4))
    a = lambda i, j: m[..., i, j]
    k[..., 0, 0], k[..., 1, 1], k[..., 2, 2] = a(0, 0) - a(1, 1) - a(2, 2), a(1, 1) - a(0, 0) - a(2, 2), a(2, 2) - a(0, 0) - a(1, 1)
    k[..., 3, 3] = a(0, 0) + a(1, 1) + a(2, 2)
    for i, j, value in ((0, 1, a(0, 1) + a(1, 0)), (0, 2, a(0, 2) + a(2, 0)), (1, 2, a(1, 2) + a(2, 1)),
                        (0, 3, a(2, 1) - a(1, 2)), (1, 3, a(0, 2) - a(2, 0)), (2, 3, a(1, 0) - a(0, 1))):
        k[..., i, j] = k[..., j, i] = value
    return np.linalg.eigh(k)[1][..., -1]


def shortest(a, b):
    """The rotation that turns one direction to another by the shortest way."""
    a, b = a / np.linalg.norm(a), b / np.linalg.norm(b)
    c = np.cross(a, b)
    x = np.array([[0, -c[2], c[1]], [c[2], 0, -c[0]], [-c[1], c[0], 0]])
    return np.eye(3) + x + x @ x / (1 + a @ b)


def frame(along, across):
    a = along / np.linalg.norm(along)
    n = np.cross(a, across)
    n /= np.linalg.norm(n)
    return np.stack([a, n, np.cross(a, n)], 1)


class Library:
    """The skeleton and the movements of one of the two animation files."""

    def __init__(self, path):
        data = Path(path).read_bytes()
        size = struct.unpack("<I", data[12:16])[0]
        self.j, self.bin = json.loads(data[20:20 + size]), data[28 + size:]
        self.nodes = self.j["nodes"]
        self.parent = {c: i for i, n in enumerate(self.nodes) for c in n.get("children", [])}
        self.index = {self.plain(n.get("name", "")): i for i, n in enumerate(self.nodes)}
        self.moves = {a["name"]: a for a in self.j["animations"]}
        self.rest = self.pose({}, 1)

    @staticmethod
    def plain(name):
        """The names of both files brought to those of BONES."""
        name = name.replace("DEF-f_", "").replace("DEF-", "").replace(".L", "_l").replace(".R", "_r").replace(".", "_")
        change = {"hips": "pelvis", "neck": "neck_01", "Head": "head", "spine_001": "spine_01", "spine_002": "spine_02", "spine_003": "spine_03"}
        for old, new in (("shoulder", "clavicle"), ("upper_arm", "upperarm"), ("forearm", "lowerarm"), ("shin", "calf"), ("toe", "ball")):
            name = name.replace(old, new)
        return change.get(name, name)

    def read(self, k):
        a = self.j["accessors"][k]
        view = self.j["bufferViews"][a["bufferView"]]
        width = {"SCALAR": 1, "VEC3": 3, "VEC4": 4}[a["type"]]
        return np.frombuffer(self.bin, np.float32, a["count"] * width, view.get("byteOffset", 0) + a.get("byteOffset", 0)).reshape(-1, width)

    def pose(self, tracks, count):
        """Turn and place of every bone over the frames, in the space of the model."""
        done = {}
        def of(i):
            if i not in done:
                n = self.nodes[i]
                turn = matrix(tracks.get((i, "rotation"), np.tile(n.get("rotation", [0, 0, 0, 1]), (count, 1))))
                at = tracks.get((i, "translation"), np.tile(n.get("translation", [0, 0, 0]), (count, 1)))
                if i in self.parent:
                    r, t = of(self.parent[i])
                    done[i] = (r @ turn, t + np.einsum("tij,tj->ti", r, at))
                else:
                    done[i] = (turn, np.asarray(at, float))
            return done[i]
        return {name: of(i) for name, i in self.index.items() if name in BONES}

    def move(self, name, rate=30):
        a = self.moves[name]
        end = max(float(self.read(s["input"])[-1, 0]) for s in a["samplers"])
        times = np.linspace(0, end, max(int(round(end * rate)), 1) + 1)
        tracks = {}
        for c in a["channels"]:
            s = a["samplers"][c["sampler"]]
            t, v = self.read(s["input"])[:, 0], self.read(s["output"]).astype(float).copy()
            if c["target"]["path"] == "scale":
                continue
            if c["target"]["path"] == "rotation":
                for k in range(1, len(v)):
                    if v[k] @ v[k - 1] < 0:
                        v[k] *= -1
            v = np.stack([np.interp(times, t, v[:, k]) for k in range(v.shape[1])], 1)
            if c["target"]["path"] == "rotation":
                v /= np.linalg.norm(v, axis=1, keepdims=True)
            tracks[(c["target"]["node"], c["target"]["path"])] = v
        return times, self.pose(tracks, len(times))


def alignments(rest, joints):
    """What turns each bone of the body from its own rest to the rest of the library."""
    ours = dict(zip(NAMES, joints))
    theirs = {n: rest[n][1][0] for n in NAMES}
    out = {n: np.eye(3) for n in NAMES}
    for e in ("_l", "_r"):
        for a, b in (("upperarm", "lowerarm"), ("lowerarm", "hand"), ("thigh", "calf"), ("calf", "foot")):
            out[a + e] = shortest(ours[b + e] - ours[a + e], theirs[b + e] - theirs[a + e])
        palm = lambda p: frame(p["middle_01" + e] - p["hand" + e], p["index_01" + e] - p["pinky_01" + e])
        out["hand" + e] = palm(theirs) @ palm(ours).T
        for f in FINGERS:
            for k in (1, 2):
                n, m = f"{f}_0{k}{e}", f"{f}_0{k + 1}{e}"
                first = out["hand" + e]
                out[n] = shortest(first @ (ours[m] - ours[n]), theirs[m] - theirs[n]) @ first
            out[f"{f}_03{e}"] = out[f"{f}_02{e}"]
    return out


def transfer(library, name, joints):
    """A movement of a library for this body: turns of the bones, and places of the pelvis."""
    times, pose = library.move(name)
    align = alignments(library.rest, joints)
    whole = {}
    for n in NAMES:
        whole[n] = pose[n][0] @ library.rest[n][0][0].T @ align[n]
    ours = dict(zip(NAMES, joints))
    ratio = (ours["thigh_l"][1] - ours["ball_l"][1]) / (library.rest["thigh_l"][1][0][1] - library.rest["ball_l"][1][0][1])
    hips = ours["pelvis"] + (pose["pelvis"][1] - library.rest["pelvis"][1][0]) * ratio
    if name == "Idle_Loop":
        # The library stands ready to fight: bring the legs most of the way to a plain stand.
        for n in NAMES:
            if n.startswith(("thigh", "calf", "foot", "ball")):
                q = quaternion(whole[n])
                q = 0.3 * q * np.sign(q[:, 3:]) + [0, 0, 0, 0.7]
                whole[n] = matrix(q / np.linalg.norm(q, axis=1, keepdims=True))
        hips[:, 0] *= 0.3
    if name == "Walk_Loop":
        # The game walks faster than the library: longer strides rather than hasty ones.
        for e in ("_l", "_r"):
            leg = pose["foot" + e][1] - pose["thigh" + e][1]
            more = -(STRIDE - 1) * np.arctan2(leg[:, 2], -leg[:, 1])
            c, s, o, i = np.cos(more), np.sin(more), np.zeros(len(more)), np.ones(len(more))
            swing = np.stack([i, o, o, o, c, -s, o, s, c], 1).reshape(-1, 3, 3)
            for n in ("thigh" + e, "calf" + e):
                whole[n] = swing @ whole[n]
    if name in ("Idle_Loop", "Walk_Loop"):
        # The lower foot stands on the ground.
        steps = (("thigh", "calf"), ("calf", "foot"), ("foot", "ball"))
        low = np.minimum(*(sum(np.einsum("tij,j->ti", whole[a + e], ours[b + e] - ours[a + e])[:, 1] for a, b in steps) for e in ("_l", "_r")))
        hips[:, 1] = ours["pelvis"][1] - ours["thigh_l"][1] + ours["ball_l"][1] - low
    turns = []
    for n, p in zip(NAMES, PARENTS):
        local = whole[n] if p < 0 else np.swapaxes(whole[NAMES[p]], 1, 2) @ whole[n]
        q = quaternion(local)
        for k in range(1, len(q)):
            if q[k] @ q[k - 1] < 0:
                q[k] *= -1
        turns.append(q)
    return times, turns, hips


# --- File ------------------------------------------------------------------------------------

class Glb:
    def __init__(self):
        self.j = {"asset": {"version": "2.0"}, "accessors": [], "bufferViews": [], "images": [], "textures": [], "samplers": [{}], "materials": []}
        self.bin = bytearray()

    def view(self, data):
        while len(self.bin) % 4:
            self.bin.append(0)
        self.j["bufferViews"].append({"buffer": 0, "byteOffset": len(self.bin), "byteLength": len(data)})
        self.bin += data
        return len(self.j["bufferViews"]) - 1

    def array(self, a, kind):
        a = np.ascontiguousarray(a)
        code = {np.dtype(np.float32): 5126, np.dtype(np.uint32): 5125, np.dtype(np.uint8): 5121}[a.dtype]
        flat = a.reshape(len(a), -1)
        self.j["accessors"].append({"bufferView": self.view(a.tobytes()), "componentType": code, "count": len(a), "type": kind,
                                    "min": flat.min(0).tolist(), "max": flat.max(0).tolist()})
        return len(self.j["accessors"]) - 1

    def texture(self, image):
        data = io.BytesIO()
        image.save(data, *(("PNG",) if image.mode == "RGBA" else ("JPEG",)), **({"optimize": True} if image.mode == "RGBA" else {"quality": 88}))
        self.j["images"].append({"bufferView": self.view(data.getvalue()), "mimeType": "image/png" if image.mode == "RGBA" else "image/jpeg"})
        self.j["textures"].append({"source": len(self.j["images"]) - 1, "sampler": 0})
        return len(self.j["textures"]) - 1

    def write(self, path):
        while len(self.bin) % 4:
            self.bin.append(0)
        self.j["buffers"] = [{"byteLength": len(self.bin)}]
        head = json.dumps(self.j, separators=(",", ":")).encode()
        head += b" " * (-len(head) % 4)
        with open(path, "wb") as f:
            f.write(struct.pack("<4sII", b"glTF", 2, 28 + len(head) + len(self.bin)))
            f.write(struct.pack("<I4s", len(head), b"JSON") + head + struct.pack("<I4s", len(self.bin), b"BIN\0") + self.bin)


def make(who, makehuman, packs, libraries, path):
    person = PEOPLE[who]
    data = makehuman / "makehuman/data"
    base, vt, groups = read_obj(data / "3dobjs/base.obj")
    for target, share in person["shape"].items():
        for line in open(data / f"targets/macrodetails/{target}.target", encoding="utf8"):
            p = line.split()
            if len(p) == 4 and not line.startswith("#"):
                base[int(p[0])] += share * np.array([float(x) for x in p[1:]])
    base /= 10.0
    rig = json.load(open(data / "rigs/default.mhskel"))
    joints = np.array([base[rig["joints"][own[0] + "____head"]].mean(0) for _, own in BONES.values()])
    raw = json.load(open(data / "rigs/default_weights.mhw"))["weights"]
    owner = {b: NAMES.index(n) for n, (_, own) in BONES.items() for b in own}
    weights = np.zeros((len(base), len(NAMES)))
    for bone, pairs in raw.items():
        b = bone
        while b not in owner:
            b = rig["bones"][b]["parent"] if b[:-2] not in owner else b[:-2]
        for k, w in pairs:
            weights[int(k), owner[b]] += w
    weights[weights.sum(1) == 0, 0] = 1
    weights /= weights.sum(1, keepdims=True)
    # Soles on the ground, whatever the shape.
    boots = fit(packs / person["boots"][0], base, weights)
    ground = boots[0][:, 1].min()
    middle = joints[NAMES.index("ball_l"), 2] * 0.5 + joints[NAMES.index("foot_l"), 2] * 0.5
    shift = np.array([0, -ground, -middle])
    base, joints = base + shift, joints + shift

    # Only the head, the neck and the hands show.
    bare = [NAMES.index(n) for n in NAMES if n in ("head", "neck_01") or n.startswith(("hand", *FINGERS))]
    shown = weights[:, bare].sum(1)
    neck = joints[NAMES.index("neck_01")]
    shown[(np.abs(base[:, 0]) < 0.09) & (base[:, 1] > neck[1] - 0.07) & (base[:, 1] < neck[1] + 0.1)] = 1
    body = [f for f in groups["body"] if min(shown[f[0]]) > 0.35]
    ports = [primitive(base, vt, body, weights, "skin", skin(packs / person["skin"], vt, body), rough=0.62)]

    def wear(folder, name, image, hem=None, **more):
        v, places, faces, w = fit(packs / folder, base, weights)
        if hem:
            # The shaft of a boot stops inside the trousers, and is drawn in there.
            faces = [f for f in faces if v[f[0], 1].max() < hem + 0.09]
            for e in ("_l", "_r"):
                leg = v[:, 0] > 0 if e == "_l" else v[:, 0] < 0
                a, b = joints[NAMES.index("foot" + e)], joints[NAMES.index("calf" + e)]
                axis = a + (b - a) * ((v[:, 1] - a[1]) / (b[1] - a[1]))[:, None]
                close = 1 - 0.35 * np.clip((v[:, 1] - hem + 0.03) / 0.05, 0, 1)
                for k in (0, 2):
                    v[:, k] = np.where(leg, axis[:, k] + (v[:, k] - axis[:, k]) * close, v[:, k])
        ports.append(primitive(v, places, faces, w, name, image, **more))
        return v, w

    def normals(path):
        return Image.open(path).convert("RGB").resize((1024, 1024), Image.LANCZOS)

    def cut(path, size=1024):
        return Image.open(path).convert("RGBA").resize((size, size), Image.LANCZOS)

    system = packs / SYSTEM
    wear(SYSTEM + "eyes/low-poly", "eyes", Image.open(system / f"eyes/materials/{person['eyes']}_eye.png").convert("RGB").resize((256, 256)).point(lambda c: int(c * 0.72)), rough=0.2)
    brows = person["brows"]
    wear(SYSTEM + f"eyebrows/{brows}", "brows", cut(system / f"eyebrows/{brows}/{brows}.png", 256), alpha=True)
    wear(SYSTEM + "eyelashes/eyelashes01", "lashes", cut(system / "eyelashes/eyelashes01/eyelashes01.png", 256), alpha=True)
    wear(person["hair"], "hair", cut(next((packs / person["hair"]).glob("*_diffuse.png"))), alpha=True, rough=0.7)
    folder, main, second = person["jacket"]
    coat, coat_w = wear(folder, "jacket", shell(packs / folder / "rescueteam_jacket.png", main, second), rough=0.85)
    folder, color = person["trousers"]
    pictures = sorted((packs / folder).glob("*.png"), key=lambda p: len(p.name))
    hem = wear(folder, "trousers", shades(next(p for p in pictures if "norm" not in p.name.lower() and "NRM" not in p.name), color),
         normal=normals(next(p for p in pictures if "norm" in p.name.lower() or "NRM" in p.name)))[0][:, 1].min()
    folder, color = person["boots"]
    wear(folder, "boots", shades(packs / folder / "Shoes_Biker_Boots.png", color), normal=normals(packs / folder / "Shoes_Biker_Boots_NRM.png"), hem=hem, rough=0.7)
    v, faces, w, paint = backpack(coat, coat_w, joints, person["pack"])
    ports.append(primitive(v, np.zeros((1, 2)), faces, w, "pack", None, color=paint))

    glb = Glb()
    j = glb.j
    j["nodes"] = []
    for k, n in enumerate(NAMES):
        at = joints[k] - (joints[PARENTS[k]] if PARENTS[k] >= 0 else 0)
        j["nodes"].append({"name": n, "translation": at.tolist(), "rotation": [0, 0, 0, 1], "children": [c for c, p in enumerate(PARENTS) if p == k]})
        if not j["nodes"][-1]["children"]:
            del j["nodes"][-1]["children"]
    prims = []
    for p in ports:
        order = np.argsort(-p["w"], 1)[:, :4]
        four = np.take_along_axis(p["w"], order, 1)
        four /= four.sum(1, keepdims=True)
        material = {"name": p["name"], "doubleSided": True, "pbrMetallicRoughness": {"metallicFactor": 0, "roughnessFactor": p["rough"]}}
        if p["image"]:
            material["pbrMetallicRoughness"]["baseColorTexture"] = {"index": glb.texture(p["image"])}
        if p["normal"]:
            material["normalTexture"] = {"index": glb.texture(p["normal"])}
        if p["alpha"]:
            material |= {"alphaMode": "MASK", "alphaCutoff": 0.4}
        j["materials"].append(material)
        prims.append({"material": len(j["materials"]) - 1, "indices": glb.array(p["i"].astype(np.uint32), "SCALAR"), "attributes": {
            "POSITION": glb.array(p["v"].astype(np.float32), "VEC3"), "NORMAL": glb.array(p["n"].astype(np.float32), "VEC3"),
            "TEXCOORD_0": glb.array(p["uv"].astype(np.float32), "VEC2"), "COLOR_0": glb.array(p["c"].astype(np.float32), "VEC3"),
            "JOINTS_0": glb.array(order.astype(np.uint8), "VEC4"), "WEIGHTS_0": glb.array(four.astype(np.float32), "VEC4")}})
    inverse = np.tile(np.eye(4, dtype=np.float32), (len(NAMES), 1, 1))
    inverse[:, 3, :3] = -joints
    j["skins"] = [{"joints": list(range(len(NAMES))), "skeleton": 0, "inverseBindMatrices": glb.array(inverse.reshape(-1, 16), "MAT4")}]
    j["meshes"] = [{"name": who, "primitives": prims}]
    j["nodes"].append({"name": "body", "mesh": 0, "skin": 0})
    j["scenes"] = [{"nodes": [0, len(NAMES)]}]
    j["scene"] = 0
    j["animations"] = []
    for called, source in MOVES.items():
        library = next(l for l in libraries if source in l.moves)
        times, turns, hips = transfer(library, source, joints)
        t = glb.array(times.astype(np.float32), "SCALAR")
        move = {"name": called, "samplers": [], "channels": []}
        for k, q in enumerate(turns):
            move["samplers"].append({"input": t, "output": glb.array(q.astype(np.float32), "VEC4")})
            move["channels"].append({"sampler": k, "target": {"node": k, "path": "rotation"}})
        move["samplers"].append({"input": t, "output": glb.array(hips.astype(np.float32), "VEC3")})
        move["channels"].append({"sampler": len(turns), "target": {"node": 0, "path": "translation"}})
        j["animations"].append(move)
    glb.write(path)
    count = sum(len(p["i"]) // 3 for p in ports)
    print(f"{path}: {count} triangles, {Path(path).stat().st_size / 1e6:.1f} MB, {max(p['v'][:, 1].max() for p in ports):.2f} m tall")


if __name__ == "__main__":
    makehuman, packs, animations, out = (Path(p) for p in sys.argv[1:5])
    files = [p for p in animations.rglob("*_Standard.glb")]
    libraries = [Library(p) for p in sorted(files)]
    out.mkdir(parents=True, exist_ok=True)
    for who in PEOPLE:
        make(who, makehuman, packs, libraries, out / f"{who}.glb")
