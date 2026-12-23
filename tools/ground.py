"""Packs the ground materials of the terrain: `ground.py TEXTURES OUT_DIR/ground`.

TEXTURES holds one folder per Poly Haven texture (CC0) with its 2k JPEG maps. Each layer
becomes two PNG files of 1024 texels: `<layer>_a.png`, colour and height, and
`<layer>_b.png`, normal x and y, roughness and occlusion. `ground.json` lists them.
"""

import json
import sys
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

import numpy as np
from PIL import Image

# Name of the layer, texture, side of a tile in meters.
LAYERS = [
    ("sand", "coast_sand_01", 7.0),
    ("wet_sand", "damp_beach_sand", 3.0),
    ("pebbles", "ganges_river_pebbles", 2.2),
    ("grass", "leafy_grass", 2.4),
    ("dry_grass", "withered_grass", 2.6),
    ("needles", "forest_leaves_04", 2.0),
    ("leaves", "dry_decay_leaves", 2.0),
    ("moss", "forest_leaves_02", 3.0),
    ("dark_litter", "forest_leaves_03", 2.3),
    ("grey_rock", "rock_boulder_dry", 5.0),
    ("cliff", "rock_face_03", 6.0),
    ("scree", "rocks_ground_01", 2.6),
    ("red_earth", "dry_ground_rocks", 4.0),
    ("mud", "brown_mud_dry", 2.0),
    ("snow", "snow_floor", 3.0),
    ("sea_rock", "rock_face_04", 4.0),
]
SIDE = 1024
# Materials of the things the player builds: colour, normals and roughness apart.
WOOD = {"planks": "weathered_brown_planks", "cut": "rough_wood"}


def read(folder: Path, *names: str, mode: str = "L") -> np.ndarray:
    for name in names:
        for path in folder.glob(f"*_{name}_2k.jpg"):
            return np.asarray(Image.open(path).convert(mode).resize((SIDE, SIDE), Image.LANCZOS))
    raise FileNotFoundError(f"{folder}: no {names}")


def pack(source: Path, out: Path, layer: tuple[str, str, float]) -> dict:
    name, texture, size = layer
    folder = source / texture
    color = read(folder, "diff", "diffuse", mode="RGB").astype(np.float32)
    height = read(folder, "disp").astype(np.float32)
    low, high = np.percentile(height, [1, 99])
    height = np.clip((height - low) / max(high - low, 1.0), 0, 1) * 255
    if name == "snow":
        color = 232 + (color - color.mean((0, 1))) * 0.25
    normal = read(folder, "nor_gl", mode="RGB")
    maps = [normal[..., 0], normal[..., 1], read(folder, "rough"), read(folder, "ao")]
    a = np.dstack([color, height]).clip(0, 255).astype(np.uint8)
    Image.fromarray(a, "RGBA").save(out / f"{name}_a.png", compress_level=3)
    Image.fromarray(np.dstack(maps), "RGBA").save(out / f"{name}_b.png", compress_level=3)
    linear = (color / 255.0) ** 2.2
    return {"name": name, "source": f"polyhaven:{texture}", "size": size, "mean": linear.mean((0, 1)).round(4).tolist()}


def copy_wood(source: Path, out: Path) -> None:
    out.mkdir(parents=True, exist_ok=True)
    for name, texture in WOOD.items():
        folder = source / texture
        Image.fromarray(read(folder, "diff", "diffuse", mode="RGB")).save(out / f"{name}_color.png")
        Image.fromarray(read(folder, "nor_gl", mode="RGB")).save(out / f"{name}_normal.png")
        Image.fromarray(read(folder, "rough")).save(out / f"{name}_rough.png")


def main() -> None:
    source, out = Path(sys.argv[1]), Path(sys.argv[2])
    out.mkdir(parents=True, exist_ok=True)
    with ThreadPoolExecutor(6) as pool:
        layers = list(pool.map(lambda layer: pack(source, out, layer), LAYERS))
    (out / "ground.json").write_text(json.dumps(layers, indent=1), encoding="utf-8")
    copy_wood(source, out.parent / "wood")


if __name__ == "__main__":
    main()
