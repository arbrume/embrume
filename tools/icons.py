"""Cuts the sheets of icons painted on magenta into `game/icons`.

    python icons.py FOLDER      FOLDER holds sheet1.png, sheet2.png and sheet3.png

Each sheet holds 4 by 4 icons, in the order of SHEETS, on a flat background.
"""

import sys
from pathlib import Path

import numpy as np
from PIL import Image

SHEETS = [
    "stone flint stick fibre rope cloth axe torch berries mussel cooked_mussel coconut mushroom rod spear venison",
    "trout char grayling salmon barbel mountain_mullet cod herring mackerel sea_bass sea_bream sardine bonito snapper parrotfish mahi_mahi",
    "cooked_fish smoked_fish cooked_venison smoked_venison hide leather coat timber raft dugout karve campfire workbench loom tanning_frame smoking_rack",
]
SIDE = 128
OUT = Path(__file__).resolve().parent.parent / "game/icons"


def cut(cell):
    """The object of a cell on nothing: magenta is what red and blue hold above green."""
    rgb = np.asarray(cell.convert("RGB"), np.float32) / 255
    r, g, b = rgb[..., 0], rgb[..., 1], rgb[..., 2]
    spill = np.clip(np.minimum(r, b) - g, 0, 1)
    # Blue fish and berries hold a little of both: only strong magenta is background.
    behind = np.clip((spill - 0.12) / 0.80, 0, 1)
    alpha = 1 - behind
    free = (rgb - behind[..., None] * np.array([1, 0, 1])) / np.maximum(alpha, 0.05)[..., None]
    # Nothing painted is purple: what is left of it is light of the background.
    left = np.clip(np.minimum(free[..., 0], free[..., 2]) - free[..., 1], 0, 1)
    free[..., 0] -= left
    free[..., 2] -= left
    alpha[alpha < 0.06] = 0
    whole = np.dstack([np.clip(free, 0, 1), alpha])
    return Image.fromarray((whole * 255).round().astype(np.uint8), "RGBA")


def fit(icon):
    """The icon in the middle of a square, with a thin margin."""
    box = icon.getchannel("A").point(lambda v: 255 if v > 24 else 0).getbbox()
    icon = icon.crop(box)
    scale = (SIDE - 8) / max(icon.size)
    size = [max(round(v * scale), 1) for v in icon.size]
    # Colours weigh as much as they cover, or the edges would turn dark.
    icon = icon.convert("RGBa").resize(size, Image.Resampling.LANCZOS).convert("RGBA")
    square = Image.new("RGBA", (SIDE, SIDE))
    square.paste(icon, ((SIDE - size[0]) // 2, (SIDE - size[1]) // 2))
    return square


def main():
    OUT.mkdir(exist_ok=True)
    for k, names in enumerate(SHEETS, 1):
        sheet = Image.open(Path(sys.argv[1], f"sheet{k}.png"))
        side = sheet.width // 4
        for n, name in enumerate(names.split()):
            x, y = n % 4 * side, n // 4 * side
            fit(cut(sheet.crop((x, y, x + side, y + side)))).save(OUT / f"{name}.png", optimize=True)


if __name__ == "__main__":
    main()
