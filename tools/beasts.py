"""What the makers of animals share (`deer.py`, `bear.py`): a smooth union of round cones about the
bones, its surface, the bones that move each point, and the file of the model."""

import json
import struct

import numpy as np


def cone(p, a, b, ra, rb, narrow):
    """Distance to a round cone, narrower along x."""
    a, b = np.array(a, np.float32), np.array(b, np.float32)
    q = p - a
    d = b - a
    t = np.clip((q @ d) / max(float(d @ d), 1e-9), 0, 1)
    off = q - t[..., None] * d
    off[..., 0] /= narrow
    return np.linalg.norm(off, axis=-1) - (ra + (rb - ra) * t)


def union(parts, low, high, step, more=(), dent=None):
    """The distance to all parts on a grid, melted into one another; and the corner of the grid."""
    low, high = np.array(low), np.array(high)
    axes = [np.arange(low[k], high[k], step, dtype=np.float32) for k in range(3)]
    grid = np.stack(np.meshgrid(*axes, indexing="ij"), -1)
    field = np.full(grid.shape[:3], 1.0, np.float32)
    for bone, a, b, ra, rb, narrow, *melt in parts:
        soft = melt[0] if melt else 0.012 if bone[-3:-2] in "34" or (ra < 0.03) else 0.045
        ends = np.array([a, b])
        reach = max(ra, rb) + 0.16
        box = tuple(slice(*np.clip(((ends[:, k].min() - reach - low[k]) / step, (ends[:, k].max() + reach - low[k]) / step), 0, len(axes[k])).astype(int)) for k in range(3))
        if 0 in field[box].shape:
            continue
        d = cone(grid[box], a, b, ra, rb, narrow)
        f = field[box]
        h = np.clip(0.5 + 0.5 * (f - d) / soft, 0, 1)
        field[box] = f + (d - f) * h - soft * h * (1 - h)
    for shape in more:
        field = np.minimum(field, shape(grid))
    if dent:
        field = np.maximum(field, -dent(grid))
    return field, low


def surface(field, low, step):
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
    points = low + step * (cells + total / count[:, None])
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


def weights(points, names, parts, more=None):
    """The part closest to a point moves it; those almost as close help. Four bones and their shares."""
    near = np.full((len(points), len(names)), 9.0)
    for bone, a, b, ra, rb, narrow, *_ in parts:
        k = names.index(bone)
        near[:, k] = np.minimum(near[:, k], cone(points, a, b, ra, rb, narrow))
    for bone, far in (more or {}).items():
        near[:, names.index(bone)] = far
    weight = np.exp(-(((near - near.min(1, keepdims=True)) / 0.035) ** 2))
    four = np.argsort(-weight, axis=1)[:, :4]
    share = np.take_along_axis(weight, four, 1)
    return four, share / share.sum(1, keepdims=True)


def whole(count, bone):
    """The bones and shares of points that hang on one bone."""
    four, share = np.zeros((count, 4), np.uint8), np.zeros((count, 4), np.float32)
    four[:, 0], share[:, 0] = bone, 1
    return four, share


def smooth(a, b, v):
    t = np.clip((v - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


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


def write(to, tool, bones, meshes):
    """Writes the skeleton `bones`, and `meshes` of name, points, faces, normals, other values, bones and shares."""
    glb = Glb()
    names = list(bones)
    nodes = []
    for name, (parent, at) in bones.items():
        start = bones[parent][1] if parent else (0, 0, 0)
        node = {"name": name, "translation": [round(a - b, 5) for a, b in zip(at, start)]}
        below = [names.index(c) for c, (p, _) in bones.items() if p == name]
        nodes.append(node | ({"children": below} if below else {}))
    f4 = np.float32
    inverse = np.tile(np.eye(4, dtype=f4), (len(names), 1, 1))
    inverse[:, 3, :3] = [-np.array(bones[b][1]) for b in names]
    skin = {"joints": list(range(len(names))), "skeleton": 0, "inverseBindMatrices": glb.add(inverse.reshape(-1, 16), "MAT4")}
    slots = {"uv": ("TEXCOORD_0", "VEC2"), "uv2": ("TEXCOORD_1", "VEC2"), "color": ("COLOR_0", "VEC4")}
    roots, out = [0], []
    for name, p, f, n, values, joint, share in meshes:
        here = {"POSITION": glb.add(p.astype(f4), "VEC3", 34962), "NORMAL": glb.add(n.astype(f4), "VEC3", 34962)}
        for key, value in values.items():
            here[slots[key][0]] = glb.add(value.astype(f4), slots[key][1], 34962)
        here |= {"JOINTS_0": glb.add(joint.astype(np.uint8), "VEC4", 34962), "WEIGHTS_0": glb.add(share.astype(f4), "VEC4", 34962)}
        out.append({"name": name, "primitives": [{"attributes": here, "indices": glb.add(f.astype(np.uint32).ravel(), "SCALAR", 34963)}]})
        nodes.append({"name": name, "mesh": len(out) - 1, "skin": 0})
        roots.append(len(nodes) - 1)
    head = json.dumps({
        "asset": {"version": "2.0", "generator": f"embrume tools/{tool}"}, "scene": 0, "scenes": [{"nodes": roots}], "nodes": nodes,
        "meshes": out, "skins": [skin], "accessors": glb.accessors, "bufferViews": glb.views, "buffers": [{"byteLength": len(glb.data)}],
    }, separators=(",", ":")).encode()
    head += b" " * (-len(head) % 4)
    data = glb.data + b"\0" * (-len(glb.data) % 4)
    with open(to, "wb") as file:
        file.write(struct.pack("<4sIIII", b"glTF", 2, 28 + len(head) + len(data), len(head), 0x4E4F534A) + head)
        file.write(struct.pack("<II", len(data), 0x004E4942) + data)
