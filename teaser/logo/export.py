"""Writes the parts of the logo as data, for its animation."""
import json, make
pts = []
at = (0, 0)
for op, p in make.SH["tree"]:
    if op in ("moveTo", "lineTo"): pts.append(tuple(p[0])); at = p[0]
    elif op == "curveTo":
        for k in range(1, 4):
            t, m = k / 3, 1 - k / 3
            pts.append(tuple(round(m**3*at[i] + 3*m*m*t*p[0][i] + 3*m*t*t*p[1][i] + t**3*p[2][i], 1) for i in (0, 1)))
        at = p[2]
# The middle of each limb, from its root to its tip, and how thick a line covers it: along these the tree grows.
LIMBS = [
    [110, [162, 745], [175, 640], [189, 555], [216, 468]],
    [58, [214, 480], [208, 430], [189, 382], [186, 336]],
    [58, [216, 480], [218, 392], [250, 325], [260, 252]],
    [64, [238, 470], [297, 392], [308, 338], [337, 273], [380, 224]], [44, [334, 300], [331, 280], [322, 212]],
    [66, [300, 392], [357, 318], [400, 273], [452, 194]], [66, [340, 330], [390, 300], [454, 263], [514, 184]],
    [72, [220, 500], [262, 452], [346, 423], [422, 338], [497, 293], [584, 236]], [40, [494, 294], [510, 268], [524, 236]],
    [48, [370, 410], [443, 355], [519, 344], [615, 306]],
    [48, [370, 400], [454, 395], [565, 354]], [40, [470, 392], [500, 402], [545, 428]],
    [58, [205, 560], [249, 506], [313, 486], [398, 442]], [52, [220, 540], [319, 490], [378, 495], [456, 468]],
]
word, wide = make.word()
json.dump({"tree": pts, "limbs": LIMBS, "back": make.BACK, "front": make.FRONT, "behind": make.BEHIND, "wave": make.WAVE, "foam": make.FOAM,
           "letters": word, "wide": wide, "high": make.HIGH}, open("../graphics/src/logo.json", "w"))
print(len(pts), wide)
