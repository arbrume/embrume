"""Makes people.motion, the movements of the castaways.

    python gait.py TAKES ANIMATIONS game/characters/man.glb game/characters/people.motion

TAKES is the folder that walks.py and actions.py fill, ANIMATIONS that of character.py. Every
movement is brought to the skeleton of the man; the game brings it to the others.

The file: b"EMBMOVE1", the length of the JSON text, the text, then for all frames of all clips
the turns of the bones (4 x int16, to their parent), the place of the pelvis from the root (3 x
float32), the speed of the root and its turning (3 x float32), and one byte whose bits tell
which feet bear weight, the left first, and whether the frame is poor.

A foot rests when it is closer to the ground than NEAR and its ball is slower than STILL, in meters
per second, plus MORE for each meter per second of the body and FAST for each above JOG; SLOWED times
that as it lands and leaves. A frame is poor when a foot jumps, faster than JUMP in meters per second
squared, or glides: closer to the ground than LOW and faster than GLIDE without resting.
"""

import json
import struct
import sys
from concurrent.futures import ProcessPoolExecutor
from functools import partial
from pathlib import Path

import numpy as np

from character import FINGERS, NAMES, PARENTS, Library, alignments, frame, matrix, quaternion, shortest

RATE = 30
# Bones that move by themselves; the fingers follow the way the hand is held.
BODY = [n for n in NAMES if not n.startswith(tuple(FINGERS))]
# Movements of the libraries: name, whether it goes round, meters per second over the ground.
LOOPS = {"jog": ("Jog_Fwd_Loop", True, 6.0), "sprint": ("Sprint_Loop", True, 7.5), "fall": ("Jump_Loop", True, 0), "jump": ("Jump_Start", False, 0),
         "land": ("Jump_Land", False, 0), "swim": ("Swim_Fwd_Loop", True, 0), "float": ("Swim_Idle_Loop", True, 0), "sit": ("Sitting_Idle_Loop", True, 0),
         "grip": ("TreeChopping_Loop", False, 0)}
# Joints of the skeleton of Kimodo, SOMA.
SOMA = {"pelvis": "Hips", "spine_01": "Spine1", "spine_02": "Spine2", "spine_03": "Chest", "neck_01": "Neck1", "head": "Head"}
for e, side in (("_l", "Left"), ("_r", "Right")):
    SOMA |= {"clavicle" + e: side + "Shoulder", "upperarm" + e: side + "Arm", "lowerarm" + e: side + "ForeArm", "hand" + e: side + "Hand",
             "thigh" + e: side + "Leg", "calf" + e: side + "Shin", "foot" + e: side + "Foot", "ball" + e: side + "ToeBase"}
# Length of a leap in meters, a rule of the fight.
LEAP = 2.3
# When a foot rests and when a frame is poor: see above.
STILL, MORE, FAST, JOG, NEAR, SLOWED = 0.5, 0.15, 0.3, 2.5, 0.06, 1.8
JUMP, LOW, GLIDE = 330, 0.03, 1.8


def rest_of(path):
    """Names and places of the joints of a model made by character.py."""
    data = Path(path).read_bytes()
    size = struct.unpack("<I", data[12:16])[0]
    nodes = json.loads(data[20:20 + size])["nodes"]
    at = np.zeros((len(NAMES), 3))
    for k, p in enumerate(PARENTS):
        assert nodes[k]["name"] == NAMES[k]
        at[k] = np.array(nodes[k]["translation"]) + (at[p] if p >= 0 else 0)
    return at


def smooth(a, seconds):
    """Gaussian smoothing along time, the ends held."""
    s = seconds * RATE
    n = int(3 * s) + 1
    w = np.exp(-0.5 * (np.arange(-n, n + 1) / s) ** 2)
    flat = np.pad(a.reshape(len(a), -1), ((n, n), (0, 0)), "edge")
    return np.stack([np.convolve(c, w / w.sum(), "valid") for c in flat.T], 1).reshape(a.shape)


def fits(theirs, ours):
    """What turns each bone of the body from its rest to that of a skeleton which stands like a T."""
    out = {n: np.eye(3) for n in BODY}
    for e, side in (("_l", 1.0), ("_r", -1.0)):
        for a, b in (("upperarm", "lowerarm"), ("lowerarm", "hand"), ("thigh", "calf"), ("calf", "foot")):
            out[a + e] = shortest(ours[b + e] - ours[a + e], theirs[b + e] - theirs[a + e])
        palm = frame(ours["middle_01" + e] - ours["hand" + e], ours["index_01" + e] - ours["pinky_01" + e])
        out["hand" + e] = frame(np.array([side, 0, 0]), np.array([0, 0, 1.0])) @ palm.T
        # Flat feet stay flat: only their heading is brought together.
        flat = lambda p: (p["ball" + e] - p["foot" + e]) * [1, 0, 1]
        out["foot" + e] = out["ball" + e] = shortest(flat(ours), flat(theirs))
    return out


def places(turn, hips, rest):
    """Places of the joints of the body from turns in space and the place of the pelvis."""
    at = {"pelvis": hips}
    for n in BODY[1:]:
        p = NAMES[PARENTS[NAMES.index(n)]]
        at[n] = at[p] + np.einsum("tij,j->ti", turn[p], rest[n] - rest[p])
    return at


def reach(turn, at, rest, e, goal):
    """Bends a leg so that its ankle comes to `goal`, the knee staying in its plane."""
    hip, knee, ankle = at["thigh" + e], at["calf" + e], at["foot" + e]
    a, b = np.linalg.norm(rest["calf" + e] - rest["thigh" + e]), np.linalg.norm(rest["foot" + e] - rest["calf" + e])
    way = goal - hip
    far = np.linalg.norm(way, axis=1, keepdims=True)
    unit = way / far
    far = np.minimum(far, (a + b) * 0.9995)
    pole = knee - hip - np.sum((knee - hip) * unit, 1, keepdims=True) * unit
    ahead = np.einsum("tij,j->ti", turn["pelvis"], [0, 0, 1.0])
    pole = pole / np.maximum(np.linalg.norm(pole, axis=1, keepdims=True), 1e-9) + ahead * 0.05
    pole -= np.sum(pole * unit, 1, keepdims=True) * unit
    pole /= np.linalg.norm(pole, axis=1, keepdims=True)
    along = (a * a - b * b + far * far) / (2 * far)
    bent = hip + unit * along + pole * np.sqrt(np.maximum(a * a - along * along, 0))
    goal = hip + unit * far
    for n, old, new in (("thigh" + e, knee - hip, bent - hip), ("calf" + e, ankle - knee, goal - bent)):
        turn[n] = np.stack([shortest(o, w) for o, w in zip(old, new)]) @ turn[n]


def runs(flags, least):
    """Stretches of true values of at least so many frames, holes shorter than that closed."""
    flags = flags.copy()
    for value in (False, True):
        edges = np.flatnonzero(np.diff(np.r_[2, flags.astype(int), 2]))
        for a, b in zip(edges, edges[1:]):
            if flags[a] == value and b - a < least and a > 0 and b < len(flags):
                flags[a:b] = not value
    edges = np.flatnonzero(np.diff(np.r_[0, flags.astype(int), 0]))
    return flags, list(zip(edges[::2], edges[1::2]))


def plant(turn, hips, rest):
    """Takes the sliding out of the resting feet, and lifts those that glide over the ground. Returns
    which feet rest, how far they slid, and in which frames one glides."""
    slid, down, glides = [], [], np.zeros(len(hips), bool)
    at = places(turn, hips, rest)
    goals = {}
    speed = np.linalg.norm(np.gradient(smooth(hips * [1, 0, 1], 0.12), axis=0), axis=1) * RATE
    still = STILL + MORE * speed + FAST * np.maximum(speed - JOG, 0)
    for e in ("_l", "_r"):
        ball = at["ball" + e]
        pace = np.linalg.norm(np.gradient(smooth(ball, 0.02), axis=0), axis=1) * RATE
        low = np.convolve(np.pad(ball[:, 1], 45, "edge"), np.ones(1), "valid")
        floor = np.array([low[k:k + 91].min() for k in range(len(ball))])
        flags, rests = runs((pace < still) & (ball[:, 1] < floor + NEAR), 3)
        # A foot also rests while it lands and leaves, slowed but not still yet.
        near = (pace < SLOWED * still) & (ball[:, 1] < floor + NEAR / 2)
        for a, b in rests:
            while a > 0 and near[a - 1]:
                a -= 1
            while b < len(near) and near[b]:
                b += 1
            flags[a:b] = True
        flags, rests = runs(flags, 3)
        # What must be added so that each rest is one place, at the height of a flat sole.
        knots, more = [], []
        for a, b in rests:
            place = np.median(ball[a:b], 0)
            place[1] = rest["ball" + e][1]
            slid.append(np.linalg.norm(ball[b - 1, ::2] - ball[a, ::2]))
            knots += range(a, b); more += list(place - ball[a:b])
        shift = np.stack([np.interp(np.arange(len(ball)), knots, np.array(more)[:, k]) for k in range(3)], 1) if knots else np.zeros_like(ball)
        goals[e] = ball + smooth(shift, 0.025)
        goals[e][:, 1] = np.maximum(goals[e][:, 1], rest["ball" + e][1] - 0.01)
        glide = ~flags & (goals[e][:, 1] < rest["ball" + e][1] + LOW) & (np.linalg.norm(np.gradient(goals[e], axis=0), axis=1) * RATE > GLIDE)
        goals[e][:, 1] += smooth(np.where(glide, LOW, 0), 0.02)
        glides |= glide
        down.append(flags)
    # The pelvis takes the shift both feet share, and comes down to where the legs reach.
    lift = smooth(sum(goals[e][:, 1] - at["ball" + e][:, 1] for e in goals) / 2, 0.15)
    hips = hips + np.stack([0 * lift, lift, 0 * lift], 1)
    at = places(turn, hips, rest)
    ankles = {e: goals[e] - np.einsum("tij,j->ti", turn["foot" + e], rest["ball" + e] - rest["foot" + e]) for e in goals}
    short = np.zeros(len(hips))
    for e in goals:
        leg = np.linalg.norm(rest["calf" + e] - rest["thigh" + e]) + np.linalg.norm(rest["foot" + e] - rest["calf" + e])
        flat = np.linalg.norm((ankles[e] - at["thigh" + e])[:, ::2], axis=1)
        high = at["thigh" + e][:, 1] - ankles[e][:, 1]
        short = np.maximum(short, high - np.sqrt(np.maximum((leg * 0.997) ** 2 - flat ** 2, 0)))
    drop = np.array([short[max(k - 3, 0):k + 4].max() for k in range(len(short))])
    hips = hips - np.stack([0 * drop, smooth(drop, 0.06), 0 * drop], 1)
    at = places(turn, hips, rest)
    for e in goals:
        reach(turn, at, rest, e, ankles[e])
    return hips, np.stack(down, 1), slid, glides


def rooted(turn, hips, heading=None):
    """The path of the body over the ground, and the pelvis and its turn as seen from it."""
    path = smooth(hips * [1, 0, 1], 0.12)
    ahead = turn["pelvis"][:, :, 2] + turn["spine_03"][:, :, 2]
    yaw = np.unwrap(np.arctan2(ahead[:, 0], ahead[:, 2])) if heading is None else heading
    yaw = smooth(yaw, 0.12)
    c, s, o, i = np.cos(yaw), np.sin(yaw), np.zeros(len(yaw)), np.ones(len(yaw))
    back = np.stack([c, o, -s, o, i, o, s, o, c], 1).reshape(-1, 3, 3)
    speed = np.einsum("tij,tj->ti", back, np.gradient(path, axis=0) * RATE)
    motion = np.stack([speed[:, 0], speed[:, 2], np.gradient(yaw) * RATE], 1)
    return {n: back @ t for n, t in turn.items()}, np.einsum("tij,tj->ti", back, hips - path), motion


def packed(turn):
    """Turns of the bones to their parents, without jumps of sign, as 16 bit numbers."""
    out = []
    for n in BODY:
        p = PARENTS[NAMES.index(n)]
        q = quaternion(turn[n] if p < 0 else np.swapaxes(turn[NAMES[p]], 1, 2) @ turn[n])
        for k in range(1, len(q)):
            if q[k] @ q[k - 1] < 0:
                q[k] *= -1
        out.append(q)
    return np.round(np.stack(out, 1) * 32767).astype("<i2")


class Book:
    """The clips, one after the other."""

    def __init__(self):
        self.clips, self.turns, self.hips, self.roots, self.feet = [], [], [], [], []

    def add(self, name, kind, goes_round, turn, hips, motion, feet, poor=0):
        first = sum(len(h) for h in self.hips)
        self.clips.append({"name": name, "kind": kind, "round": goes_round, "first": first, "count": len(hips)})
        self.turns.append(packed(turn)); self.hips.append(hips.astype("<f4")); self.roots.append(motion.astype("<f4"))
        self.feet.append((feet[:, 0] + 2 * feet[:, 1] + 4 * (np.zeros(len(hips), bool) | poor)).astype("u1"))

    def write(self, path, rest, hands):
        head = json.dumps({"rate": RATE, "bones": BODY, "parents": [BODY.index(NAMES[PARENTS[NAMES.index(n)]]) if n != "pelvis" else -1 for n in BODY],
                           "rest": {n: [round(float(x), 5) for x in rest[n]] for n in NAMES}, "hands": hands, "clips": self.clips}, separators=(",", ":")).encode()
        head += b" " * (-len(head) % 4)
        with open(path, "wb") as f:
            f.write(b"EMBMOVE1" + struct.pack("<I", len(head)) + head)
            for part in (self.turns, self.hips, self.roots, self.feet):
                f.write(np.concatenate(part).tobytes())


def loops(book, animations, rest):
    joints = np.array([rest[n] for n in NAMES])
    libraries = [Library(p) for p in sorted(animations.rglob("*_Standard.glb"))]
    hands = {}
    for name, (source, goes_round, pace) in LOOPS.items():
        library = next((l for l in libraries if source in l.moves), None)
        if library is None:
            print(f"{name}: no {source}")
            continue
        times, pose = library.move(source, RATE)
        align = alignments(library.rest, joints)
        turn = {n: pose[n][0] @ library.rest[n][0][0].T @ align[n] for n in NAMES}
        ratio = (rest["thigh_l"][1] - rest["ball_l"][1]) / (library.rest["thigh_l"][1][0][1] - library.rest["ball_l"][1][0][1])
        hips = rest["pelvis"] + (pose["pelvis"][1] - library.rest["pelvis"][1][0]) * ratio
        hips[:, ::2] -= rest["pelvis"][::2]
        at = places(turn, hips, rest)
        feet = np.zeros((len(hips), 2), bool)
        motion = np.zeros((len(hips), 3))
        if pace:
            motion[:, 1] = pace
            for k, e in enumerate(("_l", "_r")):
                back = -np.gradient(at["ball" + e][:, 2]) * RATE
                feet[:, k] = (np.abs(back - pace) < 2.0) & (at["ball" + e][:, 1] < at["ball" + e][:, 1].min() + 0.05)
        else:
            for k, e in enumerate(("_l", "_r")):
                pace_of = np.linalg.norm(np.gradient(at["ball" + e], axis=0), axis=1) * RATE
                feet[:, k] = (pace_of < STILL) & (at["ball" + e][:, 1] < rest["ball" + e][1] + 0.04)
        for hand, clip in (("open", "sit"), ("grip", "grip")):
            if clip == name:
                hands[hand] = {n: [round(float(x), 4) for x in quaternion(turn[NAMES[PARENTS[NAMES.index(n)]]][0].T @ turn[n][0])] for n in NAMES if n not in BODY}
        if name == "grip":
            continue
        book.add(name, "run" if pace else "deed", goes_round, turn, hips, motion, feet)
        print(f"{name}: {times[-1]:.2f} s, feet down {feet.mean():.2f}")
    return hands


def joined(turn, hips, frames):
    """A movement that goes round: its last frames pass into those before its start, which are cut."""
    w = np.linspace(0, 1, frames + 2)[1:-1]
    w = (w * w * (3 - 2 * w))[:, None]
    for n in turn:
        a, b = quaternion(turn[n][-frames:]), quaternion(turn[n][:frames])
        b = np.where(np.sum(a * b, 1, keepdims=True) < 0, -b, b)
        q = a * (1 - w) + b * w
        turn[n] = np.concatenate([turn[n][frames:-frames], matrix(q / np.linalg.norm(q, axis=1, keepdims=True))])
        turn[n] = np.concatenate([turn[n], turn[n][:1]])
    hips = np.concatenate([hips[frames:-frames], hips[-frames:] * (1 - w) + hips[:frames] * w])
    return turn, np.concatenate([hips, hips[:1]])


class Takes:
    """Takes of Kimodo in a folder, brought to the skeleton of the game."""

    def __init__(self, folder, rest):
        skeleton = np.load(folder / "skeleton.npz")
        self.folder, self.rest = folder, rest
        self.names = [str(n) for n in skeleton["names"]]
        theirs = {n: skeleton["rest"][self.names.index(j)] for n, j in SOMA.items()}
        self.align = fits(theirs, rest)
        self.ratio = (rest["thigh_l"][1] - rest["ball_l"][1]) / (theirs["thigh_l"][1] - theirs["ball_l"][1])

    def get(self, source, take, first=0, last=None, mirrored=False):
        data = np.load(self.folder / f"{source}.npz")
        cut = slice(first, last)
        turn = {n: data["global_rot_mats"][take, cut, self.names.index(j)].astype(float) @ self.align[n] for n, j in SOMA.items()}
        hips = data["posed_joints"][take, cut, 0].astype(float) * self.ratio
        if mirrored:
            other = lambda n: n[:-1] + {"l": "r", "r": "l"}[n[-1]] if n[-2:] in ("_l", "_r") else n
            flip = np.diag([-1.0, 1, 1])
            turn, hips = {n: flip @ turn[other(n)] @ flip for n in turn}, hips * [-1, 1, 1]
        return turn, hips


def jumps(turn, hips, rest):
    """The frames in which a foot jumps."""
    at = places(turn, hips, rest)
    out = np.zeros(len(hips), bool)
    for e in ("_l", "_r"):
        out[1:-1] |= np.linalg.norm(np.diff(at["ball" + e], 2, axis=0), axis=1) * RATE**2 > JUMP
    return out


def walk(takes, name, take, mirrored):
    turn, hips = takes.get(name, take, mirrored=mirrored)
    hips, feet, slid, glides = plant(turn, hips, takes.rest)
    return *rooted(turn, hips), feet, slid, glides | jumps(turn, hips, takes.rest)


def walks(book, takes):
    """The chosen takes of walks.py, each also mirrored."""
    from walks import CHOSEN

    wanted = [(name, take, mirrored) for name, take in CHOSEN for mirrored in (False, True)]
    with ProcessPoolExecutor() as pool:
        for (name, take, mirrored), (turn, hips, motion, feet, slid, bad) in zip(wanted, pool.map(partial(walk, takes), *zip(*wanted))):
            book.add(f"{name}_{take}" + "_mirrored" * mirrored, "stand" if name == "stand" else "walk", False, turn, hips, motion, feet, bad)
            pace = np.hypot(motion[:, 0], motion[:, 1])
            print(f"{book.clips[-1]['name']}: {len(hips) / RATE:.0f} s, at most {pace.max():.2f} m/s; resting feet slid {1000 * np.mean(slid or [0]):.0f} mm per step, {100 * bad.mean():.0f}% poor", flush=True)


def acts(book, takes, rest):
    """The chosen takes of actions.py."""
    from actions import CHOSEN

    for name, (source, take, first, last, way) in CHOSEN.items():
        turn, hips = takes.get(source, take, first, last, "mirrored" in way)
        if way == "round":
            turn, hips = joined(turn, hips, 8)
        hips, feet, slid, _ = plant(turn, hips, rest)
        if "travels" in way:
            turn, hips, motion = rooted(turn, hips, np.full(len(hips), 0.0))
            if "leap" in way:
                # What the way is too short or too long is made up in the air, where no foot slides.
                far, air = motion[:, :2].sum(0) / RATE, ~feet.any(1)
                motion[air, :2] += far * (LEAP / np.linalg.norm(far) - 1) * RATE / air.sum()
        else:
            # The place in between the feet stays put, where the action begins or, on rising, ends.
            at = places(turn, hips, rest)
            k = -1 if way == "ends" else 0
            middle = (at["ball_l"][k] + at["ball_r"][k] + at["foot_l"][k] + at["foot_r"][k]) / 4 if way != "round" else hips.mean(0)
            hips, motion = hips - middle * [1, 0, 1], np.zeros((len(hips), 3))
        book.add(name, "deed", way == "round", turn, hips, motion, feet)
        book.clips[-1]["travels"] = "travels" in way
        if "leap" in way:
            book.clips[-1]["flight"] = round(LEAP / (np.linalg.norm(motion[~feet.any(1)][:, :2], axis=1).sum() / RATE), 3)
        print(f"{name}: {len(hips) / RATE:.1f} s, feet down {feet.mean():.2f}, slid {1000 * np.mean(slid or [0]):.0f} mm per rest")


if __name__ == "__main__":
    folder, animations, man, out = (Path(p) for p in sys.argv[1:5])
    rest = dict(zip(NAMES, rest_of(man)))
    book, takes = Book(), Takes(folder, rest)
    walks(book, takes)
    hands = loops(book, animations, rest)
    acts(book, takes, rest)
    book.write(out, rest, hands)
    print(f"{out}: {sum(len(h) for h in book.hips)} frames, {out.stat().st_size / 1e6:.1f} MB")
