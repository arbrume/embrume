# Data files

The game reads these folders. None is kept in git.

| Folder | Made by | Size |
|---|---|---|
| world | `worldgen SEED FOLDER` | about 400 MB |
| `DATA/flora` | `flora WORLD DATA/flora` | about 2.3 GB |
| `DATA/ground`, `DATA/wood` | `python tools/ground.py TEXTURES DATA/ground` | about 100 MB |
| `DATA/music`, `DATA/voices` | recorded apart, optional: without them the game has no music, and the castaway's words are only written | about 60 MB |

All numbers are little-endian. x points east, z south and y up; the origin is the middle of
the map, and the sea lies at height 0. Rows run from north to south.

The world is 32 768 m wide and 16 384 m deep, and it is round: x repeats, so the last column of
every map lies beside the first, while z stops at the poles. `wrap` and `gap` of `grid.rs`, also
in `EmbrumeWorld` for the scripts and in `land.gdshaderinc` for the shaders, bring a place into the
map and give the shortest way between two.

## World

| File | Content |
|---|---|
| `world.json` | seed, sizes, number of trees, species, streams, sites, start; written last |
| `heights.bin` | 8192 × 4096 `f32`, meters |
| `ground.bin` | 4096 × 2048 × 4 bytes: temperature (0 is −15 °C, 255 is 30 °C), moisture, light under the trees, wetness (topographic index / 20; 255 marks the bed of a stream) |
| `biome.bin` | 4096 × 2048 bytes, the order of `Biome` in `climate.rs` |
| `canopy.bin` | 4096 × 2048 × 4 bytes: height of the canopy in 0.25 m, cover, most common species + 1, ice: the share of the sea under floes × 200, and 255 on a shelf |
| `trees.bin` | see below |
| `cliffs.bin` | see below; missing when no shore takes cliffs |

Heights between the samples follow a Catmull-Rom surface. `Grid::sample_cubic` in Rust and
`land_height` in the shaders must agree, or things float above the ground.

`trees.bin` starts with 128 × 64 + 1 `u32`, the index of the first tree of each tile of 256 m,
then holds trees of 8 bytes, the tallest of a tile first:

| Field | Type | Unit |
|---|---|---|
| x, z | `u16`, `u16` | 1/65 536 of the side of the tile |
| height | `u16` | centimeters |
| species | `u8` | index in `world.json` |
| seed | `u8` | chooses the variant and the turn |

A tree is named by its index in this file: a saved game lists the felled ones that way, so it
only fits the world it was made in, and its file is named after a hash of the land and trees.

`world.json` gives each species its height and diameter when grown, and the density of its
wood, green and dry, in kg/m³. Rafts float on the first and hulls on the second. A stream is a
list of `[x, level, z, width]`.

`sites` holds one special place for each main island, chosen by `sites.rs`; `EmbrumeWorld.sites()`
gives them to the scripts, with vectors for places and directions:

| Key | In the scripts | Content |
|---|---|---|
| `id` | `id` | the island: `first`, `boreal`, `dry`, `tropics`, `south`, `ice` |
| `form` | `form` | `cave`, `stump`, `needle`, `crater`, `arch`, `tower` |
| `climate` | `climate` | `temperate`, `boreal`, `savanna`, `tropical`, `polar` |
| `place` | `place: Vector3` | middle of level ground of 40 × 40 m; for the cave, its threshold |
| `toward` | `direction: Vector3` | the way it looks, level and of length 1: the hill or the landmark is behind |
| `beach` | `beach: Vector3` | a landing for boats from which one can walk there |
| `mark` | `mark: Vector3` | foot of the landmark; for the cave, the summit of its hill; for the crater, its middle |
| `tall` | `tall` | height of the landmark over its foot, 0 for the cave |

A world made before the sites has none, and the list is empty.

`start` is the place `[x, y, z]` on the sand of the cliffs of the first island where the game is to
begin (`cliffs.rs`).

### The cliffs

`cliffs.bin` (`Crags` in `crags.rs`) is a row of parts, each a `u64` count of bytes and then the
bytes. Places are in meters from `middle`, so that they may cross the seam.

| Part | Content |
|---|---|
| head | `u32`, `u32`: `CRAG`, version 1. The game refuses another version: make the world again |
| place | 4 `f32`: `middle` x, z in the world; `low` x, z, the first sample of the maps |
| size | 2 `u64`: samples of the maps along x and z, one per meter |
| floor, top | `i16` each, centimeters: the sand and the sea floor, also in caves; what is seen from above |
| rim | `i8`, 0.25 m: distance to the edge of the cliffs, positive in the rock; 127 where there are none |
| light | `u8`: share of the sky seen from the floor |
| bricks | `u32` for each cube of 8 m from 16 m under the sea to 112 m over it, y first, then x and z: its number in the next part, or outside (2³² − 1), air (− 2), rock (− 3) |
| distances | 17³ `i8` for each brick, x first, then z and y, 0.5 m apart: distance to the rock, 127 is 2 m |

Then three parts for each piece of the surface, to the end of the file: 3 `i32` (corner x, z; level
of detail 0 to 3, or 99 for the sand in the caves), vertices of 20 bytes, and `u32` triangles.

| Field | Type | Unit |
|---|---|---|
| place | 3 `i16` | 1/256 m from the middle of the piece at height 0 |
| stratum | `i16` | centimeters up the stack of beds |
| normal, sky | 4 `i8` | 1/127; share of the sky seen |
| colour, soil | 4 `u8` | sRGB; share of soil |
| fill | `u32` | share of the red sand of a sinkhole, 255 is all |

### Floating ice

No file lists the floes and the icebergs: `native/world/src/ice.rs` makes them from the place
alone, the same at every visit and for everybody.

- The shelves are ground, in `heights.bin`, with the biome `Ice`. `inside(x, z)` tells how far a
  place lies behind their front, and `pack(x, z)` the share of the sea under floes.
- Floes: the sea is cut into cells of 26 m, with one floe at most in each, more often and larger
  where the pack is close. A floe is a polygon of nine corners with a height over the water
  (`Floe::of`).
- Icebergs: the same in cells of 420 m, up to about 1.7 km before the front, where the sea is deep
  enough (`Berg::of`). Each has one of six shapes, which `berg.rs` makes, a radius, a height and a
  turn.
- `EmbrumeIce` gives them to the game: `floes` and `bergs` to draw a strip of the map, `floe` for
  what lies under a place, `touch` for what stops a hull or a swimmer.

## Plants

`flora.json` describes models and textures; `flora.bin` holds their arrays, which the JSON
finds by offset and length. The structures are in `native/world/src/flora.rs`.

- Species below 28 are those of `world.json`; the next ones are the undergrowth, then the
  things that are no plants: rocks, stumps, fallen trunks and mushrooms (`THINGS` in
  `native/world/src/floor.rs`). The game finds the last two groups by `key`, so that plants
  made before a new one was added still load.
- For a thing `trunk_radius` is the radius of what stops a walker and `crown_radius` half its
  length.
- `species/KEY.toml` is the Arbrume species each tree was grown from: the preset, with the values
  of its own that `species.rs` lays over it (hazel), its roots, the foot of its trunk, and the
  witches' brooms or the mistletoe on its branches.
- A model has up to three meshes, the finest first, then an impostor: 8 × 8 views of 256
  texels in octahedral order.
- A level marked `caster` is never seen: it casts the shadow of the plant.
- Vertex colours carry the occlusion of the crown. The four wind bytes are the place along the
  trunk, the place along the branch, the flutter of the leaf and the phase of the branch.
- The colours of the impostors are BC1, dithered; every other texture is BC3. All hold their levels.

## Ground

`ground.json` lists the layers in the order the terrain shader indexes them. `NAME_a.png` is
colour and height; `NAME_b.png` is normal x and y, roughness and occlusion.

## Movements of people

`game/characters/people.motion`, made by `tools/gait.py`: `EMBMOVE1`, the length of a JSON text as
`u32`, and the text, which names the bones, their parents and places, the open and the closed hand, and
the clips with their first frame and their number of frames. Then, for all frames of all clips, 30 a
second:

| Part | Type | Unit |
|---|---|---|
| turn of each bone to its parent | 4 × `i16`, a quaternion x, y, z, w | 1/32 767 |
| place of the pelvis from the root | 3 × `f32` | meters |
| speed of the root sideways and ahead, and its turning | 3 × `f32` | m/s, m/s, rad/s |
| feet that bear weight | `u8`, bit 0 the left, bit 1 the right; bit 2: poorly captured, avoided | |

`native/motion` plays them. It looks about seven times a second for the captured moment that best
goes on with the posture and the way the keys ask for, holds the resting feet where they stand, and
bends the legs to the slope or the step under them. On a steady straight way it stays in one stride that
goes round (a clip of kind `walk` or `run` with `round`) instead of looking for another moment.

## Music and voices

MP3 files, read when they are first needed.

- `music/NAME.mp3`: the pieces named in `PIECES` of `game/scripts/music.gd`, several for a mood if wished.
- `voices/man/KEY.mp3` and `voices/woman/KEY.mp3`: the lines of `LINES` in `game/scripts/thoughts.gd`.
  The words stay in the picture as long as the recording lasts.
