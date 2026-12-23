# Embrume

A survival game on an archipelago whose every tree is grown by
[Arbrume](https://github.com/arbrume/arbrume). Cut off on a beach, you gather, fell trees and
build boats to sail from tundra to rainforest.

It is a demo and test bed for Arbrume, not a finished game: there are no animals or enemies yet.

| | |
|---|---|
| ![Tundra and snow](docs/images/tundra.jpg)<br>Tundra and snow | ![A stream in the boreal forest](docs/images/stream.jpg)<br>A stream in the boreal forest |
| ![Sunset between the islands](docs/images/sunset.jpg)<br>Sunset between the islands | ![The archipelago from the air](docs/images/islands.jpg)<br>The archipelago from the air |
| ![Beech wood](docs/images/temperate_forest.jpg)<br>Beech wood | ![The first beach](docs/images/beach.jpg)<br>The first beach |
| ![Rain in the beech wood](docs/images/rain.jpg)<br>Rain in the beech wood | ![Savanna](docs/images/savanna.jpg)<br>Savanna |

The world is made by simulation rather than painted:

- **Land.** An archipelago with mountains on a map of 16 × 16 km, shaped by uplift and river erosion.
- **Climate.** Temperature from latitude and height, rain from the prevailing winds and the
  relief. The map squeezes 74° N to 11° N into its 16 km.
- **Forests.** Arbrume's ecosystem model grows 28 real species for 250 years; they compete for
  light, water and warmth. A world holds more than three million trees, each with its own place,
  height and species, and each can be felled.
- **Weather.** Lows and highs cross the map and bring wind, clouds, rain and fog.
- **Sea.** Waves follow the wind of the last hours. Boats float by the water they displace, and
  their wood sets how high.

## Build

You need Rust, Godot 4.7, and Python with NumPy and Pillow. From the root:

```sh
cargo build --release --manifest-path native/Cargo.toml
mkdir -p game/bin && cp native/target/release/embrume_godot.dll game/bin/

native/target/release/worldgen 21 WORLD            # 3 minutes
native/target/release/flora WORLD DATA/flora      # 5 minutes
python tools/ground.py TEXTURES DATA/ground       # Poly Haven textures, see the script

godot --path game --headless --import             # once, and after adding a script
godot --path game -- --world=WORLD --data=DATA
```

Tried on Windows with an RTX 5070. The plants alone take about 2 GB of video memory.

## Checks

```sh
cargo test --release --manifest-path native/Cargo.toml
godot --path game -- --world=WORLD --data=DATA --new --script=res://checks/play.gd  # plays by itself, two minutes; --parts=build,sail,save plays a part
godot --path game -- --world=WORLD --data=DATA --new --script=res://checks/mouse.gd  # the captured mouse, some seconds
godot --path game -- --world=WORLD --data=DATA --new --script=res://checks/castaway.gd --who=woman  # the choice, the movements, the camera
godot --path game -- --world=WORLD --data=DATA --new --script=res://checks/restart.gd --who=man  # Restart, clicked in the menu
godot --path game -- --world=WORLD --data=DATA --live --new --script=res://checks/live.gd --who=man  # a note, a reload
godot --path game -- --world=WORLD --data=DATA --new --script=res://checks/clouds.gd  # flicker of the clouds, and graphics time without the forest
```

## Documentation

- [Playing](docs/play.md): keys, survival, boats
- [How the world is made](docs/world.md): the models and their sources
- [Data files](docs/data.md): formats of worlds and plants
- [Debug mode](docs/live.md): notes on the picture, mending the game while it runs

## Licence

GPL-3.0-or-later, like Arbrume. Ground and wood textures are from
[Poly Haven](https://polyhaven.com) (CC0). Godot and godot-rust are under their own licences.

The castaways in `game/characters` are put together by `tools/character.py`, which changed the
colours, the cut of the boots and the badges of the jacket, from:

| Part | Author | Licence |
|---|---|---|
| Bodies, skins, eyes, brows, lashes, hair and skeleton: [MakeHuman](https://github.com/makehumancommunity/makehuman) and its [system assets](https://static.makehumancommunity.org/assets/assetpacks/makehuman_system_assets.html) | MakeHuman team | [CC0](https://creativecommons.org/publicdomain/zero/1.0/) |
| Jackets: EMT uniform jacket, male and female ([suits 03](https://static.makehumancommunity.org/assets/assetpacks/suits03.html)) | Elvaerwyn and punkduck | [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/) |
| Trousers of the man: cargo pants ([pants 01](https://static.makehumancommunity.org/assets/assetpacks/pants01.html)) | Cortu Johnstone | CC0 |
| Trousers of the woman: male trousers 2 ([pants 02](https://static.makehumancommunity.org/assets/assetpacks/pants02.html)) | Mindfront | CC BY 4.0 |
| Boots: biker boots, male and female ([shoes 03](https://static.makehumancommunity.org/assets/assetpacks/shoes03.html)) | Mindfront | CC BY 4.0 |
| Movements: Universal Animation Library [1](https://quaternius.com/packs/universalanimationlibrary.html) and [2](https://quaternius.com/packs/universalanimationlibrary2.html) | Quaternius | CC0 |
| Backpacks | made by the script | GPL-3.0-or-later |
