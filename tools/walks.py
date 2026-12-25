"""Makes the takes of people who get about: they walk, run, turn and stop along given paths.

    python walks.py KIMODO WEIGHTS OUT [NAME...]

The models and the folder OUT are those of actions.py. Each of `paths` gets takes in OUT/NAME.npz;
the good ones go in CHOSEN, which gait.py reads, each also mirrored. The leaps are chosen in
actions.py.
"""

import sys
from pathlib import Path

import numpy as np

from actions import RATE, SEED, loaded

# Takes of a path, and frames between the places that are given. A run comes clean less often, and
# better with more freedom.
TAKES, APART = 4, 8
RUNS, FREE = 16, 20
CALM = "A person walks at a relaxed, natural pace with an upright posture, the arms swinging loosely."
BRISK = "A person walks briskly and upright with natural strides, the arms swinging."
SLOW = "A person strolls slowly and calmly, upright and relaxed."
JOG = "A person jogs at an easy pace with a natural stride."
RUN = "A person runs forward at a steady pace, upright."
TURN = "A person runs, plants the foot and changes direction sharply, then runs on."
SIDE = "A person sidesteps calmly, facing forward, upright."
BACK = "A person walks backward calmly, upright."
STAND = "A person stands still, relaxed and upright, breathing calmly, shifting the weight a little."
LEAP = "A person in a low fighting stance leaps {} in one big explosive jump, both feet in the air, and lands in the stance with bent knees."
ROUND = "A person standing upright turns around on the spot with small steps, then stands still."

# Path and take: the most upright, on the straightest legs, among those that keep to the path.
CHOSEN = [
    ("stand", 0),
    ("slow_on", 0), ("slow_on", 3), ("slow_bends", 0), ("slow_corner_l", 2), ("slow_corner_r", 1), ("slow_about", 1),
    ("calm_on", 3), ("calm_on", 0), ("calm_bends", 0), ("calm_bends", 1), ("calm_corner_l", 0), ("calm_corner_r", 1), ("calm_about", 1), ("calm_about", 3),
    ("walk_on", 3), ("walk_on", 1), ("walk_bends", 0), ("walk_bends", 3), ("walk_corner_l", 1), ("walk_corner_l", 2), ("walk_corner_r", 0), ("walk_about", 1), ("walk_about", 2),
    ("brisk_on", 0), ("brisk_on", 3), ("brisk_bends", 0), ("brisk_corner_l", 0), ("brisk_corner_r", 1), ("brisk_about", 0),
    ("side_l_a", 1), ("side_l_b", 1), ("side_r_a", 0), ("side_r_b", 1), ("back_a", 1), ("back_b", 2), ("slant_a", 0), ("slant_b", 0),
    ("round_60_r", 3), ("round_120_r", 3), ("round_180_r", 3),
    ("jog_on", 1), ("jog_on", 0), ("jog_45_r", 0), ("jog_90_l", 2), ("jog_90_r", 1), ("jog_135_l", 2), ("jog_135_r", 0), ("jog_180_l", 3), ("jog_180_r", 1),
    ("run_on", 12), ("run_on", 2), ("run_bends", 4), ("run_45_l", 10), ("run_45_r", 8), ("run_90_l", 1), ("run_90_r", 0), ("run_135_l", 2), ("run_135_r", 12), ("run_180_l", 11), ("run_180_r", 1),
    ("fast_on", 12), ("fast_on", 7), ("fast_bends", 3), ("fast_45_r", 10), ("fast_90_l", 6), ("fast_90_r", 6), ("fast_135_l", 7),
]


def paths():
    """Name: words, seconds, how fast the velocity comes to what is asked (1/s), and what is
    asked from a second on: speed ahead, speed to the left, heading in degrees."""
    out = {}
    for name, v, words in (("slow", 0.8, SLOW), ("calm", 1.3, CALM), ("walk", 1.7, CALM), ("brisk", 2.1, BRISK)):
        out[f"{name}_on"] = (words, 7, 6.0, [(0, 0, 0, 0), (0.8, v, 0, 0), (5.4, 0, 0, 0)])
        out[f"{name}_bends"] = (words, 9, 4.0, [(0, v, 0, 0), (1.5, v, 0, 45), (3.0, v, 0, 0), (4.5, v, 0, -45), (6.0, v, 0, -90), (7.5, v, 0, 0)])
        out[f"{name}_corner_l"] = (words, 6, 6.0, [(0, v, 0, 0), (2.4, v, 0, 90)])
        out[f"{name}_corner_r"] = (words, 6, 6.0, [(0, v, 0, 0), (2.4, v, 0, -90)])
        out[f"{name}_about"] = (words, 7, 6.0, [(0, v, 0, 0), (2.4, v, 0, 180), (5.8, 0, 0, 180)])
    for name, v in (("a", 0.7), ("b", 1.2)):
        out[f"side_l_{name}"] = (SIDE, 6, 6.0, [(0, 0, 0, 0), (0.7, 0, v, 0), (4.6, 0, 0, 0)])
        out[f"side_r_{name}"] = (SIDE, 6, 6.0, [(0, 0, 0, 0), (0.7, 0, -v, 0), (4.6, 0, 0, 0)])
        out[f"back_{name}"] = (BACK, 6, 6.0, [(0, 0, 0, 0), (0.7, -v, 0, 0), (4.6, 0, 0, 0)])
        d = v * 0.7
        out[f"slant_{name}"] = (SIDE, 9, 6.0, [(0, d, d, 0), (2.2, d, -d, 0), (4.4, -d, -d, 0), (6.6, -d, d, 0)])
    for name, v, words in (("jog", 3.3, JOG), ("run", 4.4, RUN), ("fast", 5.4, RUN)):
        out[f"{name}_on"] = (words, 6, 6.0, [(0, 0, 0, 0), (0.6, v, 0, 0), (4.6, 0, 0, 0)])
        out[f"{name}_bends"] = (words, 8, 3.5, [(0, v, 0, 0), (1.5, v, 0, 40), (3.0, v, 0, 0), (4.5, v, 0, -40), (6.0, v, 0, 0)])
        for angle in (45, 90, 135, 180):
            for sign, side in ((1, "l"), (-1, "r")):
                out[f"{name}_{angle}_{side}"] = (TURN if angle > 45 else words, 5, 5.0, [(0, v, 0, 0), (2.0, v, 0, angle * sign)])
    for angle in (60, 120, 180):
        for sign, side in ((1, "l"), (-1, "r")):
            out[f"round_{angle}_{side}"] = (ROUND, 4, 6.0, [(0, 0, 0, 0), (1.0, 0, 0, angle * sign)])
    # A leap of 2.3 m, as long as the rule of the fight.
    for name, ahead, left, words in (("front", 1, 0, "far forward"), ("back", -1, 0, "far backward"), ("right", 0, -1, "far sideways to the right")):
        out[f"leap_{name}"] = (LEAP.format(words), 3, 14.0, [(0, 0, 0, 0), (0.7, 5.5 * ahead, 5.5 * left, 0), (1.12, 0, 0, 0)])
    out["stand"] = (STAND, 10, 6.0, [(0, 0, 0, 0)])
    return out


def course(seconds, grip, legs):
    """Place and heading at each frame."""
    way = lambda yaw, leg: np.array([np.sin(yaw) * leg[1] + np.cos(yaw) * leg[2], np.cos(yaw) * leg[1] - np.sin(yaw) * leg[2]])
    at, heading = np.zeros((seconds * RATE, 2)), np.zeros(seconds * RATE)
    yaw, place = np.radians(legs[0][3]), np.zeros(2)
    speed = way(yaw, legs[0])
    for k in range(len(at)):
        leg = [x for x in legs if x[0] <= k / RATE][-1]
        goal = np.radians(leg[3])
        yaw += (goal - yaw) * (1 - np.exp(-(grip + 1) / RATE))
        speed = speed + (way(goal, leg) - speed) * (1 - np.exp(-grip / RATE))
        place = place + speed / RATE
        at[k], heading[k] = place, yaw
    return at, heading


def make(kimodo, weights, out, only):
    import torch

    model = loaded(kimodo, weights)
    from kimodo.constraints import Root2DConstraintSet

    numbers = lambda a: torch.tensor(np.asarray(a), dtype=torch.float32, device="cuda")
    out.mkdir(parents=True, exist_ok=True)
    for name, (words, seconds, grip, legs) in paths().items():
        if only and name not in only:
            continue
        at, yaw = course(seconds, grip, legs)
        fast = name.startswith(("run", "fast"))
        takes, k = RUNS if fast else TAKES, np.arange(0, len(at), FREE if fast else APART)
        facing = np.stack([np.cos(yaw[k]), np.sin(yaw[k])], 1)
        torch.manual_seed(SEED)
        with torch.no_grad():
            path = Root2DConstraintSet(model.motion_rep.skeleton, torch.tensor(k), numbers(at[k]), global_root_heading=numbers(facing))
            made = model([words] * takes, len(at), 100, constraint_lst=[path], first_heading_angle=numbers([yaw[0]] * takes), return_numpy=True, progress_bar=lambda steps: steps)
        np.savez_compressed(out / f"{name}.npz", path=at, yaw=yaw, **{k: made[k] for k in ("posed_joints", "global_rot_mats")})
        print(f"{name}: {takes} takes of {seconds} s", flush=True)


if __name__ == "__main__":
    make(*(Path(p) for p in sys.argv[1:4]), sys.argv[4:])
