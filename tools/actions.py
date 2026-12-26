"""Makes the takes of what the castaways do: chop, cast, throw, fall and so on, from words.

    python actions.py KIMODO WEIGHTS OUT [NAME...]
    python actions.py --draw OUT PICTURES [NAME...]

The movements come from Kimodo-SOMA-RP-v1.2 of NVIDIA. KIMODO is a clone of github.com/nv-tlabs/kimodo.
WEIGHTS holds three folders fetched from huggingface.co: Kimodo-SOMA-RP-v1.2 (nvidia), qwen
(Qwen/Qwen3-Embedding-0.6B) and adapter (ubaada/kimodo-qwen3-0.6b-adapter), which together read
the words in place of the encoder of the paper. Needs torch, transformers, hydra-core, peft,
scipy, einops and 3 GB on the graphics card.

Each action gets TAKES takes in OUT/NAME.npz. `--draw` shows them as stick figures, one row for
each take; the good ones go in CHOSEN, which gait.py reads.

In CHOSEN, the leaps are takes of walks.py. A movement goes `round`, `travels` over the ground,
`ends` at the place of the castaway or `stays` at it; it is `mirrored` for the left, and a `leap`
must be as long as the rule says.
"""

import json
import os
import sys
from pathlib import Path

import numpy as np

TAKES, SEED, RATE = 8, 1, 30
# Action: seconds, words.
WORDS = {
    "chop": (4, "A person stands and swings an axe with both hands into a tree trunk in front of them, chopping it with strong sideways swings, again and again."),
    "reel": (5, "A person stands holding a fishing rod in the left hand and turns the reel with the right hand, leaning back and pulling a fish in."),
    "steer": (5, "A person sits at the stern of a boat and holds the tiller with one hand, pushing and pulling it to steer."),
    "gather": (3, "A person bends down, picks something up from the ground with the right hand and stands up again."),
    "pluck": (3, "A person stands and picks fruit from a bush at chest height with the right hand."),
    "eat": (4, "A person stands and eats food held in the right hand, bringing it to the mouth and chewing."),
    "lie": (5, "A person standing sits down on the ground and then lies down on their back to sleep."),
    "rise": (5, "A person lying on their back on the ground sits up and then stands up."),
    "block": (2.5, "A person raises both arms in front of the face to block a hit and holds the guard."),
    "stagger": (2.5, "A person is hit in the chest and staggers backward, then finds their balance again."),
    "fall": (3, "A person is knocked over and falls backward to the ground, ending lying on their back."),
    "wake": (7, "A person lies face down on the beach, wakes up slowly, pushes up with the arms onto the knees, and stands up."),
    "cast3": (3, "A person swings a long fishing rod with both hands back over the right shoulder, then quickly forward overhead, and holds it out in front."),
    "hold_rod": (5, "A person stands still and holds a fishing rod out in front of the body with both hands, waiting and looking at the water."),
    "paddle3": (5, "A person sits on a chair and makes canoe paddling strokes with both arms on the right side of the body, twisting the shoulders."),
    "hoist2": (5, "A person pulls a rope down hand over hand, reaching up high with one hand after the other, without stopping."),
    "build2": (4, "A person repeatedly hammers with the right hand, the forearm swinging up and down fast in front of the chest, the left hand holding the workpiece."),
    "thrust3": (2.5, "A person in a fighting stance lunges and stabs forward with a bayonet held in both hands."),
    "hew": (2.5, "A person swings an axe down from over the right shoulder with the right hand, hitting something in front of them."),
    "guard_bare": (6, "A person stands in a boxing guard, fists raised in front of the chin, swaying lightly on the spot."),
    "guard_axe2": (6, "A person holds a staff horizontally with both hands in front of the chest, ready to defend, standing still."),
    "guard_spear": (6, "A person stands in a fighting stance and points a spear forward with both hands at waist height, ready."),
    "parry": (2, "A person holding a staff with both hands in front of the chest is hit on it, recoils and holds."),
    "throw2": (3, "A person standing holds a javelin over the shoulder with the right hand and throws it hard forward."),
    "cold": (8, "A person stands shivering with cold, arms wrapped tightly around the chest, shoulders raised."),
    "storm_walk": (8, "A person walks forward against a very strong wind, leaning far forward, one arm raised in front of the face."),
    "load_walk": (8, "A person walks forward carrying a very heavy backpack, bent forward, hands holding the shoulder straps."),
    "wade": (8, "A person wades through waist-deep water, arms raised to the sides above the water, pushing forward slowly."),
    "hard_landing": (3, "A person jumps down from a high wall, lands heavily in a deep squat with hands on the ground, and stands up slowly."),
}
# Movement of the game: action, take, first and last frame, and the words explained above.
CHOSEN = {
    "chop": ("chop", 6, 48, 72, "stays"),
    "reel": ("reel", 4, 53, 118, "round"),
    "steer": ("steer", 7, 14, 146, "round"),
    "gather": ("gather", 5, 12, 66, "stays"),
    "pluck": ("pluck", 7, 10, 68, "stays"),
    "eat": ("eat", 0, 4, 68, "stays"),
    "lie": ("lie", 5, 36, 104, "travels"),
    "rise": ("rise", 7, 62, 149, "travels"),
    "block": ("block", 0, 6, 46, "stays"),
    "stagger": ("stagger", 6, 4, 60, "travels"),
    "topple": ("fall", 6, 6, 58, "travels"),
    "wake": ("wake", 7, 40, 190, "ends"),
    "cast": ("cast3", 6, 59, 89, "stays"),
    "angle": ("hold_rod", 1, 14, 136, "round"),
    "paddle": ("paddle3", 5, 10, 64, "round"),
    "hoist": ("hoist2", 0, 60, 104, "round"),
    "build": ("build2", 2, 2, 44, "stays"),
    "throw": ("throw2", 4, 14, 66, "stays"),
    "strike": ("hew", 3, 28, 64, "stays"),
    "thrust": ("thrust3", 0, 34, 72, "stays"),
    "dodge_forward": ("leap_front", 5, 17, 60, "travels leap"),
    "dodge_back": ("leap_back", 3, 14, 52, "travels leap"),
    "dodge_right": ("leap_right", 5, 13, 50, "travels leap"),
    "dodge_left": ("leap_right", 5, 13, 50, "mirrored travels leap"),
    "guard_spear": ("guard_spear", 0, 10, 120, "round"),
    "guard_axe": ("guard_axe2", 5, 10, 120, "round"),
    "guard_bare": ("guard_bare", 3, 5, 170, "round"),
    "parry": ("parry", 5, 36, 56, "stays"),
    "cold": ("cold", 7, 37, 150, "round"),
    "storm": ("storm_walk", 6, 55, 220, "round"),
    "load": ("load_walk", 7, 20, 200, "round"),
    "wade": ("wade", 2, 18, 200, "round"),
    "land_hard": ("hard_landing", 2, 49, 86, "stays"),
}


def reader(weights):
    """What turns words into the numbers that Kimodo understands."""
    import torch
    from safetensors.torch import load_file
    from torch import nn
    from transformers import AutoModel, AutoTokenizer

    setup = json.loads((weights / "adapter/config.json").read_text())
    parts = load_file(str(weights / "adapter/adapter.safetensors"))
    base = AutoModel.from_pretrained(str(weights / "qwen"), dtype=torch.float32)
    modules, scale = dict(base.named_modules()), setup["lora"]["lora_alpha"] / setup["lora"]["r"]
    for key in (k for k in parts if "lora_A" in k):
        name = key.split("lora.", 1)[1].split(".lora_A")[0].replace("base_model.model.", "")
        modules[name].weight.data += scale * (parts[key.replace("lora_A", "lora_B")].float() @ parts[key].float())
    size = setup["projector"]
    wide = size["hidden_dim"]
    layers = [nn.Linear(size["in_dim"], wide), nn.LayerNorm(wide), nn.GELU(), nn.Identity(), nn.Linear(wide, wide), nn.LayerNorm(wide), nn.GELU(), nn.Identity(), nn.Linear(wide, size["out_dim"])]

    class Reader(nn.Module):
        def __init__(self):
            super().__init__()
            self.llm_dim = size["out_dim"]
            self.tokens = AutoTokenizer.from_pretrained(str(weights / "qwen"), padding_side="left")
            self.base, self.out = base, nn.Sequential(*layers)
            self.out.load_state_dict({k.removeprefix("projector.net."): v.float() for k, v in parts.items() if k.startswith("projector.net.")})

        def get_device(self):
            return next(self.out.parameters()).device

        @torch.no_grad()
        def forward(self, words):
            many = [words] if isinstance(words, str) else words
            result = torch.zeros(len(many), 1, self.llm_dim, device=self.get_device())
            full = [k for k, t in enumerate(many) if t.strip()]
            if full:
                asked = self.tokens([many[k] for k in full], padding=True, truncation=True, max_length=256, return_tensors="pt").to(self.get_device())
                last = self.base(**asked).last_hidden_state[:, -1]
                result[full, 0] = self.out(nn.functional.normalize(last.float(), dim=-1))
            return (result[0], 1) if isinstance(words, str) else (result, [1] * len(many))

    return Reader()


def loaded(kimodo, weights):
    """Kimodo on the graphics card, with the reader above."""
    import torch

    sys.path.insert(0, str(kimodo))
    os.environ["CHECKPOINT_DIR"] = str(weights)
    from kimodo.model.load_model import load_model

    model = load_model("Kimodo-SOMA-RP-v1.2", device="cuda", text_encoder=reader(weights).to("cuda").eval())
    whole = model.denoiser.forward

    def quick(*a, **k):
        with torch.autocast("cuda", dtype=torch.bfloat16):
            return whole(*a, **k).float()

    model.denoiser.forward = quick
    return model


def make(kimodo, weights, out, only):
    import torch

    model = loaded(kimodo, weights)
    out.mkdir(parents=True, exist_ok=True)
    shape = model.output_skeleton
    np.savez(out / "skeleton.npz", rest=shape.neutral_joints.cpu().numpy(), names=[n for n, _ in shape.bone_order_names_with_parents],
             parents=[p or "" for _, p in shape.bone_order_names_with_parents])
    for name, (seconds, words) in WORDS.items():
        if only and name not in only:
            continue
        torch.manual_seed(SEED)
        with torch.no_grad():
            made = model([words] * TAKES, int(seconds * RATE), 100, return_numpy=True, progress_bar=lambda steps: steps)
        np.savez_compressed(out / f"{name}.npz", **{k: made[k] for k in ("posed_joints", "global_rot_mats")})
        print(f"{name}: {TAKES} takes of {seconds} s", flush=True)


def draw(out, pictures, only, across=14):
    """Stick figures seen from the front left, the right side of the body in red."""
    from PIL import Image, ImageDraw

    skeleton = np.load(out / "skeleton.npz")
    names, parents = list(skeleton["names"]), list(skeleton["parents"])
    wide, high, scale = 130, 190, 85
    c, s = np.cos(0.7), np.sin(0.7)
    pictures.mkdir(parents=True, exist_ok=True)
    for name in only or WORDS:
        takes = np.load(out / f"{name}.npz")["posed_joints"]
        sheet = Image.new("RGB", (wide * across, high * len(takes)), "white")
        pen = ImageDraw.Draw(sheet)
        for row, take in enumerate(takes):
            low = high * (row + 1) - 14
            for k in range(across):
                frame = round(k * (len(take) - 1) / (across - 1))
                p = take[frame] - take[0, 0] * [1, 0, 1]
                at = np.stack([(p[:, 2] * c + p[:, 0] * s) * scale + wide * k + wide / 2 - 15, low - (p[:, 1] + 0.15 * (p[:, 2] * s - p[:, 0] * c)) * scale], 1)
                for bone, parent in zip(names, parents):
                    if parent:
                        colour = "#c33" if bone.startswith("Right") else "#36c" if bone.startswith("Left") else "#222"
                        pen.line([tuple(at[names.index(parent)]), tuple(at[names.index(bone)])], colour, 1 if "Hand" in bone else 3)
                pen.text((wide * k + 3, high * row + 2), str(frame), "black")
            pen.line([(0, low), (wide * across, low)], "#ccc")
        sheet.save(pictures / f"{name}.png")


if __name__ == "__main__":
    if sys.argv[1] == "--draw":
        draw(Path(sys.argv[2]), Path(sys.argv[3]), sys.argv[4:])
    else:
        make(*(Path(p) for p in sys.argv[1:4]), sys.argv[4:])
