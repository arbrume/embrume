# Embrume

A survival game on an archipelago whose every tree is grown by
[Arbrume](https://github.com/arbrume/arbrume). Cut off on a beach, you gather, fell trees and
build a house, fish, hunt, and make boats to sail from tundra to rainforest.

It is a demo and test bed for Arbrume, not a finished game: fish, deer, bears, wolves, sabre-toothed cats and mammoths are the only animals, and the first island has none that hunts you.

| | |
|---|---|
| ![Tundra and snow](docs/images/tundra.jpg)<br>Tundra and snow | ![A stream in the boreal forest](docs/images/stream.jpg)<br>A stream in the boreal forest |
| ![Sunset between the islands](docs/images/sunset.jpg)<br>Sunset between the islands | ![The archipelago from the air](docs/images/islands.jpg)<br>The archipelago from the air |
| ![Beech wood](docs/images/temperate_forest.jpg)<br>Beech wood | ![The first beach](docs/images/beach.jpg)<br>The first beach |
| ![Rain in the beech wood](docs/images/rain.jpg)<br>Rain in the beech wood | ![Savanna](docs/images/savanna.jpg)<br>Savanna |

The world is made by simulation rather than painted:

- **Land.** Archipelagos with mountains on a round world of 33 × 16 km, shaped by uplift and river erosion:
  sail east long enough and you come back from the west. Shelves of ice close it in the north and the south.
- **Climate.** Temperature from latitude and height, rain from the prevailing winds and the
  relief. The map squeezes 78° N to 78° S into its 16 km.
- **Forests.** Arbrume's ecosystem model grows 28 real species for 250 years; they compete for
  light, water and warmth. A world holds nearly six million trees, each with its own place,
  height and species, and each can be felled.
- **Weather.** Lows and highs cross the map and bring wind, clouds, rain and fog. Storms wear weak buildings,
  put out fires and damage boats.
- **Sea.** Waves follow the wind of the last hours. Boats float by the water they displace, and
  their wood sets how high.

## Build

You need Rust, Godot 4.7, and Python with NumPy and Pillow. From the root:

```sh
cargo build --release --manifest-path native/Cargo.toml
mkdir -p game/bin && cp native/target/release/embrume_godot.dll game/bin/

native/target/release/worldgen 21 WORLD            # 7 minutes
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
godot --path game -- --world=WORLD --data=DATA --new --who=man --script=res://checks/sounds.gd  # steps on every ground, one minute; --record=FOLDER keeps what is heard
godot --path game -- --world=WORLD --data=DATA --new --script=res://checks/ice.gd  # boats against the ice, a swimmer on a floe; --parts=look,air --pictures=FOLDER takes pictures of the ice and the islands
godot --path game -- --world=WORLD --data=DATA --new --script=res://checks/sites.gd  # the special places: level, reached on foot, solid landmarks; --parts=sea,near,above --pictures=FOLDER shows each
godot --path game -- --world=WORLD --data=DATA --new --script=res://checks/floor.gd  # rocks, stumps, fallen trunks, mushrooms; --pictures=FOLDER shows each
godot --path game -- --world=WORLD --data=DATA --new --script=res://checks/plants.gd --pictures=FOLDER  # the small plants up close
godot --path game -- --world=WORLD --data=DATA --new --script=res://checks/castaway.gd --who=woman  # the choice, the movements, the camera
godot --path game -- --world=WORLD --data=DATA --new --script=res://checks/gait.gd --who=man  # sliding and floating of the feet, delay after the keys, cost; --parts=walk,slope,stairs plays a part
godot --path game -- --world=WORLD --data=DATA --new --script=res://checks/deeds.gd --who=man  # chopping, fishing, fighting, lying down, paddling, steering, hoisting; --parts=work,fight,bed,aboard plays a part, --pictures=FOLDER keeps moments
godot --path game -- --world=WORLD --data=DATA --new --script=res://checks/restart.gd --who=man  # Restart, clicked in the menu; with --test --who=woman, that she stays
godot --path game -- --world=WORLD --data=DATA --live --new --script=res://checks/live.gd --who=man  # a note, a reload
godot --path game -- --world=WORLD --data=DATA --new --script=res://checks/handover.gd --who=man  # a second game takes over without an error, and finishes what the first was saying; with --test --who=woman, what the test mode hands over
godot --path game -- --world=WORLD --data=DATA --new --script=res://checks/bag.gd  # grass for fibre, the screen of the bag, clicked, and cooking at a fire; --parts=fibre,screen,keys,wounds,cooking plays a part
godot --path game -- --world=WORLD --data=DATA --new --script=res://checks/build.gd  # builds, furnishes, saves and takes down a hut
godot --path game -- --world=WORLD --data=DATA --new --script=res://checks/wild.gd  # fish and deer where they should live, no tree in a stream, a catch and a hunt; --parts=trunks,biomes,herd,hunt plays a part
godot --path game -- --world=WORLD --data=DATA --new --script=res://checks/bears.gd  # what draws bears, what they do and what drives them off; --parts=home,store,house,guard,carry,fear,hunt,cornered,surprised,saved plays a part
godot --path game -- --world=WORLD --data=DATA --new --script=res://checks/gaits.gd --animals=all  # how well the feet of the animals hold; --parts=film --pictures=FOLDER films them, --parts=cost measures their time on the graphics card
godot --path game -- --world=WORLD --data=DATA --new --script=res://checks/great_bear.gd --pictures=FOLDER  # the moves of the great bear
godot --path game -- --world=WORLD --data=DATA --new --script=res://checks/great_fight.gd  # fights with the great bear, with and without care; --parts=careful,careless,still,leaves,stays plays a part
godot --path game -- --world=WORLD --data=DATA --new --script=res://checks/hunters.gd  # wolves, sabre-toothed cats and mammoths, by day and at night; --parts=homes,streamed,day,night,facing,fire,losses,stalked,seen,dodged,dead,herd,cost plays a part
godot --path game -- --world=WORLD --data=DATA --new --script=res://checks/tutorial.gd  # the tutorial, step by step
godot --path game -- --world=WORLD --data=DATA --new --script=res://checks/opening.gd  # the waking, the voice, the music, the light at night; --pictures=FOLDER shows them
godot --path game -- --world=WORLD --data=DATA --new --script=res://checks/dying.gd  # what a death leaves on land and at sea, and where one wakes; --parts=ashore,asea,seam,awkward,beds,kept plays a part
godot --path game -- --world=WORLD --data=DATA --new --script=res://checks/blows.gd  # blows given and taken, wounds, falls; --parts=rules,taken,wounds,given,deer,falls,thrown,kept plays a part
godot --path game -- --world=WORLD --data=DATA --new --script=res://checks/storm.gd  # signs of a storm, what it does to people, buildings, fires and boats, anchors, fog; --parts=rules,signs,open,houses,camp,sails,hulls,anchors,mist,seam,kept plays a part
godot --path game -- --world=WORLD --data=DATA --test --new --script=res://checks/chapters.gd  # begins every chapter of the test mode, and goes through its menu; --parts=north,bear,menu plays some of it, --pictures=FOLDER shows them
godot --path game -- --world=WORLD --data=DATA --new --script=res://checks/graph.gd  # everything can be found or made, no island and no thing is idle; --parts=whole,chain,uses,world plays a part
godot --path game -- --world=WORLD --data=DATA --new --script=res://checks/islands.gd  # old stations, raw things, bronze, heat, cold, better boats; --parts=kiln,furnace,great_loom,resin_works,ice_workshop,seams,tools,warm,heat,cold,boats,kept_all,leave plays a part, --pictures=FOLDER shows them
godot --path game -- --world=WORLD --data=DATA --new --who=man --script=res://checks/cave.gd  # the cave: way in, walls, camera, dark, chamber, table, a game saved inside; --parts=see --pictures=FOLDER shows it with the time of the graphics card
godot --path game -- --world=WORLD --data=DATA --new --who=man --script=res://checks/cliffs.gd  # the limestone coast: the first beach, walls, caves, falls, swimming, boats, camera, cost; --parts=beach,faces plays a part, --parts=see --pictures=FOLDER shows it
godot --path game -- --world=WORLD --data=DATA --new --script=res://checks/clouds.gd  # flicker of the clouds, and graphics time without the forest
godot --path game -- --world=WORLD --data=DATA --new --who=man --script=res://checks/horizon.gd --pictures=FOLDER  # the curved horizon, near and far; --radii=0,80000 compares it with a flat world, --parts=near,boats,islands,summit,light plays a part
godot --path game --fixed-fps 30 -- --world=WORLD --data=DATA --new --who=man --script=res://checks/round.gd  # a boat goes around the world both ways, and two boats touch over the seam; --parts=still,east,west,touch,downwind,lanes,drift plays a part
godot --path game --write-movie FILM.avi --fixed-fps 60 -- --world=WORLD --data=DATA --new --script=res://checks/film.gd --who=man --takes=raft,sailing  # films staged shots, and prints the frames of each; --stills=FOLDER saves pictures of them instead
```

## Documentation

- [Playing](docs/play.md): keys, survival, storms, building, fishing, deer, blows, boats
- [How the world is made](docs/world.md): the models and their sources
- [Data files](docs/data.md): formats of worlds and plants
- [Test mode](docs/test.md): later parts of the game, weather and hours from a menu
- [Debug mode](docs/live.md): notes on the picture, mending the game while it runs
- [The teaser](teaser/README.md): its script, voices, cut and logo, and how to make it again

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
| Backpacks | made by the script | GPL-3.0-or-later |

Their movements are in `game/characters/people.motion`, made by `tools/gait.py`, which brings each to
the skeleton of the man and keeps the resting feet from sliding, from the parts below. An axe, a spear or a rod goes along a path
set by hand in `game/scripts/wielding.gd`, and the arms follow it.

| Part | Author | Licence |
|---|---|---|
| Standing, walking, turning: motion captures of [RoboMoCap](https://huggingface.co/datasets/BitRobot/robomocap), locomotion primitives, brought to this skeleton, cut and mirrored by `tools/captured.py` and `tools/gait.py` | BitRobot | CC BY 4.0 |
| Running, sidesteps, walking backwards | made from words and paths by `tools/walks.py` with [Kimodo](https://github.com/nv-tlabs/kimodo) of NVIDIA | GPL-3.0-or-later |
| Jumping, falling, swimming, sitting, the shape of the hands: Universal Animation Library [1](https://quaternius.com/packs/universalanimationlibrary.html) and [2](https://quaternius.com/packs/universalanimationlibrary2.html) | Quaternius | CC0 |
| Chopping, casting, paddling, fighting, wading, the postures in cold and storm and the other actions | made from words by `tools/actions.py` with [Kimodo](https://github.com/nv-tlabs/kimodo) of NVIDIA | GPL-3.0-or-later |

The animals in `game/animals` are made by scripts alone, which share `tools/beasts.py`:
`python tools/deer.py game/animals/deer.glb`, `python tools/bear.py black game/animals/black_bear.glb` and
`python tools/bear.py great game/animals/great_bear.glb`, and `python tools/hunters.py wolf game/animals/wolf.glb` or
`cat game/animals/sabre_cat.glb`, and `python tools/mammoth.py game/animals/mammoth.glb`. The voices of the bears, wolves and mammoths come from
`python tools/bear_voice.py game/sounds`, without recordings.

The icons in `game/icons` are cut out of painted sheets by `tools/icons.py`; `tools/bound_icons.py`
puts those of the bandage and the anchor stone together from them, and `tools/island_icons.py`
draws those of the later islands.

The other sounds in `game/sounds` are made by `tools/sounds.py`, which cuts, filters and mixes these recordings;
wind, leaves, rain and surf are made by the script alone. RECORDINGS is the folder it reads, with the
archives unpacked:

| Folder of RECORDINGS | Recording | Author | Licence |
|---|---|---|---|
| `tinyworlds` | [Different steps on wood, stone, leaves, gravel and mud](https://opengameart.org/content/different-steps-on-wood-stone-leaves-gravel-and-mud) | TinyWorlds | CC0 |
| `fantozzi` | [Fantozzi's footsteps](https://opengameart.org/content/fantozzis-footsteps-grasssand-stone) | Fantozzi | CC0 |
| `surfaces` | [Footsteps on different surfaces](https://opengameart.org/content/footsteps-on-different-surfaces): gravel from Ali_6868 (CC0), water from EminYILDIRIM and swuing | see the page | [CC BY 3.0](https://creativecommons.org/licenses/by/3.0/) |
| `snow` | [9 wet snow steps](https://opengameart.org/content/9-wet-snow-steps) | Iwan Gabovitch | CC0 |
| `snowgravel` | [42 snow and gravel footsteps](https://opengameart.org/content/42-snow-and-gravel-footsteps) | Corsica_S | CC0 |
| `nature` | [Nature sounds pack](https://opengameart.org/content/nature-sounds-pack): grass, foliage, stream | Antoinemax | CC BY 4.0 |
| `wood` | [35 wooden cracks, hits and destructions](https://opengameart.org/content/35-wooden-crackshitsdestructions) | Independent.nu | CC0 |
| `crickets/a.mp3` | [Crickets ambient noise](https://opengameart.org/content/crickets-ambient-noise-loopable) | see the page | CC0 |
| `birds_NAME/a.ogg` | [Blackbird](https://commons.wikimedia.org/wiki/File:Turdus_merula_2.ogg), [chiffchaff](https://commons.wikimedia.org/wiki/File:Phylloscopus_collybita.ogg), [willow warbler](https://commons.wikimedia.org/wiki/File:Phylloscopus_trochilus_2.ogg), [wood warbler](https://commons.wikimedia.org/wiki/File:Phylloscopus_sibilatrix.ogg) | Mysid | public domain |
| | [Robin](https://commons.wikimedia.org/wiki/File:Erithacus_rubecula_chirping.ogg) | Amada44 | CC BY 3.0 |
| | [Woodpecker](https://commons.wikimedia.org/wiki/File:Woodpecker_tapping.ogg) | U.S. Fish and Wildlife Service | public domain |
| | [Cicada](https://commons.wikimedia.org/wiki/File:Cicada_orni.ogg) | DavidDelon | public domain |
