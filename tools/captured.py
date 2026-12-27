"""Walks of a real person, from RoboMoCap (huggingface.co/datasets/BitRobot/robomocap, CC BY 4.0).

    python captured.py FOLDER

fetches the sessions of `SESSIONS` into FOLDER, which gait.py reads. All are of one man, so that
the castaway has one way of walking. The set was captured with markers, 120 times a second.
"""

import sys
import urllib.request
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

import numpy as np

SOURCE = "https://huggingface.co/datasets/BitRobot/robomocap/resolve/main/actions/locomotion_primitives/{}/session_{}/raw/mocap/Body0.bvh"
RATE = 30
JOINTS = {"pelvis": "Hips", "spine_01": "Spine", "spine_02": "Spine1", "spine_03": "Spine3", "neck_01": "Neck", "head": "Head"}
for e, side in (("_l", "Left"), ("_r", "Right")):
    JOINTS |= {"clavicle" + e: side + "Shoulder", "upperarm" + e: side + "Arm", "lowerarm" + e: side + "ForeArm", "hand" + e: side + "Hand",
               "thigh" + e: side + "UpLeg", "calf" + e: side + "Leg", "foot" + e: side + "Foot", "ball" + e: side + "ToeBase"}
# Session and seconds of it: starts, stops, bends and turns.
SESSIONS = {"P01_001": 20, "P03_001": 24, "P03_002": 24, "P04_001": 24, "P06_001": 24, "P07_001": 24, "P08_001": 24, "P09_001": 24, "P10_001": 24, "P10_002": 24, "P11_001": 24,
            "P11_002": 24, "P12_001": 24, "P15_001": 24, "P17_001": 24, "P18_001": 24, "P18_002": 24, "P19_002": 24, "P21_002": 40, "P23_001": 40, "P34_001": 24}
# Those in which straight steps are looked for, to walk on and on.
STRAIGHT = ["P01_001", "P01_002", "P03_001", "P03_002", "P04_001", "P04_002", "P06_001", "P06_002", "P07_001", "P07_002", "P34_001", "P02_001", "P02_002", "L03_001", "L03_002"]
# Speeds of the walks that go round, in meters per second.
PACES = [0.8, 1.0, 1.2, 1.4, 1.55]


def turned(angle, axis):
    c, s, o, i = np.cos(angle), np.sin(angle), np.zeros(len(angle)), np.ones(len(angle))
    parts = {"X": [i, o, o, o, c, -s, o, s, c], "Y": [c, o, s, o, i, o, -s, o, c], "Z": [c, -s, o, s, c, o, o, o, i]}[axis]
    return np.stack(parts, 1).reshape(-1, 3, 3)


def read(path):
    """Names of the joints, their places at rest, and at each frame their places and turns in space."""
    names, parents, offsets, channels, above = [], [], [], [], []
    with open(path) as text:
        for line in text:
            words = line.split()
            if words[:1] in (["ROOT"], ["JOINT"]):
                names.append(words[1]); parents.append(above[-1] if above else -1); joint = len(names) - 1
            elif words[:1] == ["End"]:
                joint = None
            elif words == ["{"]:
                above.append(joint)
            elif words == ["}"]:
                above.pop()
            elif words[:1] == ["OFFSET"] and joint is not None:
                offsets.append([float(w) / 100 for w in words[1:]])
            elif words[:1] == ["CHANNELS"]:
                channels.append(words[2:])
            elif words[:2] == ["Frame", "Time:"]:
                every = round(1 / float(words[2]) / RATE)
                break
        rows = np.array([line.split() for k, line in enumerate(text) if k % every == 0 and line.strip()], dtype=float)
    rest, at, turn, k = [], [], [], 0
    for j, p in enumerate(parents):
        rest.append(np.array(offsets[j]) + (rest[p] if p >= 0 else 0))
        way, own = np.tile(offsets[j], (len(rows), 1)), np.tile(np.eye(3), (len(rows), 1, 1))
        for c in channels[j]:
            if c.endswith("position"):
                way[:, "XYZ".index(c[0])] = rows[:, k] / 100
            else:
                own = own @ turned(np.radians(rows[:, k]), c[0])
            k += 1
        turn.append(turn[p] @ own if p >= 0 else own)
        at.append(at[p] + np.einsum("tij,tj->ti", turn[p], way) if p >= 0 else way)
    return names, np.array(rest), np.stack(at, 1), np.stack(turn, 1)


def fetch(folder):
    folder.mkdir(parents=True, exist_ok=True)

    def one(name):
        to = folder / f"{name}.bvh"
        if not to.exists():
            urllib.request.urlretrieve(SOURCE.format(*name.split("_")), to)

    with ThreadPoolExecutor(6) as pool:
        list(pool.map(one, sorted({*SESSIONS, *STRAIGHT})))


if __name__ == "__main__":
    fetch(Path(sys.argv[1]))
