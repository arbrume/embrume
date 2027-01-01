# How the world is made

Generation runs once, in `native/world`; the weather and the sea run while you play, in the
same crate. The game itself is in `game/`, and `native/godot` joins the two.

## Land (`land.rs`, `terrain.rs`, `water.rs`)

1. Blocks of crust rise (`islands.rs`): a large island in each belt of climate with small ones
   about it, middle ones far from the first, and stepping stones. The ocean stays open for about 4 km
   on either side of the seam, where the east of the map meets the west.
2. Rivers erode them by the stream power law, solved implicitly (Braun and Willett 2013) on the
   drainage of a priority flood (Barnes et al. 2014), as Cordonnier et al. (2016) do.
3. The land is drowned to its share of the map, which leaves rias, straits and skerries.
4. Slopes are brought under what their rock holds, from about 30° in soft rock to 57° in cliffs.
   The cold islands and the island of the tropics hold slopes up to 1.7 times as steep, or their
   summits would slide down to those of the others.
5. Streams, valley floors and beaches are cut into the final map of 4 m samples.
6. Limestone cliffs are cut into one shore of the first island (`cliffs.rs`, below).
7. Shelves of ice are laid over both ends (`ice.rs`). A warm current holds the northern one back
   before the first island.
8. A special place is chosen on each main island (`sites.rs`) and its ground made ready:
   - its landmark shows from boats 2.5 km off on as many sides as can be found, over the woods and the
     curve of the world, and best against the sky. The place looks the way from which it shows best;
   - one can walk there from a landing, on slopes under 31°. The ground is made level over 40 × 40 m.
     In the tropics it is the floor of a crater with a breach;
   - on the first island it is a threshold in the slope of the highest hill, with at least 14 m of
     ground over the floor of a hall 38 m wide, 50 m in. From there one can walk over most of the island.
   `cargo test -- --include-ignored` checks this and the first beach in five worlds.

### The limestone coast (`cliffs.rs`)

The first island has 1.8 km of cliffs like those of the Algarve, made with `arbrume-geology`:

- **Where**: the shore that lies most open to the swell from the south-west, with hills that do not
  rise at once, among those to which one can walk from the highest hill, where the cave is.
- **Before the rivers**, a bench of level beds about 23 m high is raised along it. It stands up to
  140 m out from the old shore and dies out against the hills. In up to four valleys it is left out,
  so that one can walk from the beach inland.
- **After the rivers**, the sea cuts the bench on cells of 0.5 m, and the height map takes the cliff
  tops, the sand and the sea floor. It holds the line of the coast only: 4 m samples have no room for
  ledges, arches and caves.
- **The first beach** is the sand at the mouth of the valley with most cliffs about it, stored as
  `start` in `world.json`. A new game begins there.
- **For the game** the rock is worked out once and kept in `cliffs.bin` (`crags.rs`, format in
  `data.md`): what it looks like at four levels of detail, how far every place near it is from it,
  and how much of the sky is seen from there.

In the game (`crags.gd`, `EmbrumeCrag`):

- **Within 12 m of the edge of the cliffs** the rock takes the place of the height map, on both
  sides. Between 8 and 12 m inland it is lifted or lowered to meet the land. The terrain is not
  drawn there, but for the sand and the sea floor up to the rock.
- **Every question about the ground** goes through `Landscape` and `EmbrumeWorld.height`: `height` is
  what one sees from above, `EmbrumeWorld.bed` the sand or the sea floor, also under a roof.
- **Walkers, swimmers, boats and the camera** are pushed out of the rock by its distance, as in the cave.
- **Pieces of 128 m** are drawn with cells of 0.5 m up to 200 m away, 1 m up to 420 m, 2 m up to
  1000 m and 4 m beyond.
- **Nothing grows** on faces, at their edge and at their foot (`Crags::is_bare`), and no tree on the
  beaches (`Crags::takes_tree`).

`cargo run --release -p embrume-world --example coast -- WORLD SEED OUT` cuts the cliffs into a copy
of a finished world without cliffs, in a minute or two. The forest and the maps of the ground stay
those of the old coast there; a whole `worldgen` makes them anew.

### Landmarks (`landmark.rs`, `landmarks.gd`)

A needle of rock, an arch, the stump of a giant tree and a tower of ice stand behind the sites of
four islands, 94 to 140 m high, their middle 78 m behind that of the level ground; the crater smokes.
Each solid is a function that gives the distance to its surface.
The picture is cut out of it by surface nets (Gibson 1998), and walkers are pushed out of the same solid.

## Climate (`climate.rs`)

The latitude goes from 78° N to 78° S down the map: slowly over the belts with large islands, fast
over the straits between them. The south has the climates of the north, mirrored, and both are in
late spring. Temperature falls with latitude and height. West winds in the middle latitudes and
trades near the equator bring rain, which relief wrings out on one side and withholds on the other. Biomes follow Whittaker's diagram, with the tree line of Köppen.

This squeeze is the one great liberty: 16 km stand for 17 000, and heights cool the air as if
they were a little over twice as great, so that summits reach the tree line and the snow.

## Forests (`forest.rs`, `species.rs`)

Arbrume's ecosystem simulation runs for 250 years over windows of the map, on cells of 2 m.
Trees sprout, shade each other, thin and die by their light, moisture and temperature ranges.
Two things are added to it, in belts narrower than its cells can favour: willows and poplars on
stream banks, and coconut palms on warm strands. Four are taken away:

- two thirds of the plants under 5 m, which are more than a view can show;
- part of the trees of dry open woods;
- trees where the warmest month is cold: all of them at 8 °C, none at 11 °C;
- trees that stand under the crown of one about as tall.

`flora` then grows each species with Arbrume at three ages, two plants each, and makes their
levels of detail. Each starts from a preset of Arbrume. `species.rs` adds roots that show and a trunk
that spreads into them to most trees, witches' brooms to silver firs and mistletoe to black poplars. It
also lays values of its own over the preset of the hazel: many stems, broad toothed leaves, and shaded
branches that live on, or the oldest bushes would be bare.
The small plants of the ground and of the sea floor are grown from presets as they are, and the game
scatters them around you.

The simulation grows a wood as tall at its rim as at its heart. As the game loads a world,
`native/godot/src/edges.rs` softens the rim in memory: the line wanders, gaps open, shrubs of the
climate close it, trees rise over about 40 m, and salt wind keeps them low up to 130 m behind a
shore. Copses and open woods without a heart stay as grown. Those distances are chosen by eye. A
tree keeps its place and its index, so saved games still fit.
Then `clear_streams` in `native/godot/src/world.rs` takes away the trees that stand in the water of a
stream as it is drawn, from bank to bank. The files stay as they are, and so do the indices.

## Forest floor (`floor.rs`, `native/godot/src/scenery.rs`)

`flora` also makes the things that are no plants, with `arbrume-floor`: rocks of four shapes, sawn
and snapped stumps, fallen trunks with or without their root plate, and mushrooms. Each kind has a
few models, of set sizes, decay and moss.

The game places them, and no file lists them: what lies on a plot of 36 m follows from the
position alone, so it is the same at every visit. Each plot is cut into cells that hold one thing
at most, if it is clear of the trees and of what already lies there:

- dead wood, 9 m: under the trees, more where it is moist, conifer, birch or broadleaf by biome.
  A trunk lies only where the ground is close to a straight line under it;
- rocks, 4.5 m: more on slopes, along streams and in some fields, sunk deeper on steep ground;
- mushrooms, 3 m: in moist shade, many in some places and none in most.

The same shapes stop a walker, or carry one up a low step. Every share is chosen by eye.

## Fish, deer and bears (`fish.gd`, `shoals.gd`, `deer.gd`, `herds.gd`, `bear.gd`, `bears.gd`, `great_bear.gd`, `hunters.gd`, `four_legs.gd`)

Each kind of fish has a range of mean temperature, and of depth in the sea or of width in the streams;
what a place holds follows from these. The game keeps up to 34 fish within 30 m of you, all made
from one body with other proportions, fins and patterns.

The map is cut into cells of 220 m. A little over half of those in a biome with deer have a herd,
whose kind, number and place follow from the cell alone. The five species share one body and
skeleton (`tools/deer.py`), scaled and coloured. The ranges come from what is commonly known of the
species; they, the numbers and the senses are set by hand.

Deer and bears move by one rule, `FourLegs`: nothing is recorded. A gait says when in the stride each
foot lands, how long a stride takes at a speed and which share of it a foot stands; times grow with the
root of the size. A foot that stands keeps its place in the world until its share is over or the leg
can no longer reach, and the legs are bent to fit. Body, neck and tail follow the slope, the turn and
the stride. `checks/gaits.gd` measures how far standing feet slide. Walk, running walk and canter
of the bears follow measurements of grizzly bears by C. L. Shine (thesis, 2015); bears do not trot. The other
gaits are set by eye. A new animal is a model with the same names of bones, and its list of gaits.

The homes of the two bears follow from the seed: open to walk, 150 to 420 m from the first beach. What
smells (`Bears.smells`) has a reach that grows with the root of its weight and with the wind; the strongest
draws the bear, which looks for a way through open doors a meter at a time. The reaches, the patience and
the blows are set by hand. Their fur is up to 12 thin layers over the skin (`pelt.gdshader`), fewer
with the distance and none beyond 30 m.

`Hunters` places wolves, sabre-toothed cats and mammoths: the seed decides for each cell of 512 m whether a den is
there, by the biome at its place. The island of the first beach is left out, by a walk over its land in steps
of 64 m. `Wolves` decides for a pack (`packs`) and then for each wolf, `SabreCats` for each cat alone,
`Mammoths` for a herd (`herds`); all are drawn by `Bear` with the looks, gaits and actions of `Beasts`. The dead are kept with the bears'.

`GreatBear` is one opponent in a round arena: `setup(landscape, player, middle, radius, pillars)`, each pillar
a `Vector3` whose y is its radius. The floor is what `Landscape.land_at` gives there, or `ground` when that was
set before. `written` and `restore` are for the saved game. `advance` holds what it is and does,
apart from its drawing. Its health and blows are set by hand.

## Raw things and old stations (`graph.gd`, `seams.gd`, `stations.gd`)

`graph.gd` holds everything that can be found and made as data: the islands, the things, the recipes, the
stations, and where each raw thing comes from. The bag, the crafting and the gathering all read it, and
`checks/graph.gd` proves that everything can be reached, that nothing needs itself, that no island can
be left out and that every thing is good for something.

Things to pick up lie in cells of 4 m, at most one in each. Clay, roots, ores, cotton and the like follow
the rules of `Graph.FOUND`: biomes, a belt of latitudes, a kind of place (the wet bank of a stream, a slope, a
wood, a beach, the trunk of a tree) and a share of the cells there. The shares are chosen by eye.

Each station stands on its island at the edge of the site that `world.json` gives for it (`sites`), or else on the
nearest level and open ground to the middle of the island, in the biomes of its raw things. Its state (`Stations.all`) is kept apart from its look
(`ruins.gd`), and its load is done at an hour of the clock, near or far.

## Weather and sky (`weather.rs`, `sky.gdshader`, `clouds.gdshader`)

Everything is a function of the seed and the hour. Pressure systems drift east, and west in the trades. The wind follows
their gradient; clouds, rain and a cold front follow the lows, fog the calm and damp air. The
systems are as small as the map, so a depression passes in about a day. Everything that a storm does to people,
buildings, fires and boats follows from this wind, at the hour of the game (`storm.gd`, `wear.gd`,
`seaworthy.gd`); checks and the [test mode](test.md) can force the weather with `sky.forced`,
which the drawn clouds do not follow.

The sky scatters sunlight once in air and haze. The clouds are shaped by that same weather map, so
a front can be seen coming, and their shadow falls on land, forest and sea. They are marched
through on panoramas of the sky, a strip per frame (`clouds.gd`); the sky moves the last two with
the wind and fades from one to the other, which keeps the clouds from flickering.

The first stars show with the sun five degrees down. The moon stands opposite the sun, always
full, and is drawn three times its real size so that its plains and the rays of its young craters show.

## Sea (`sea.rs`, `sea.gdshader`)

Sixty waves have fixed directions and lengths. Their heights relax towards the JONSWAP spectrum
of the wind, so a swell outlives its storm. The shader and the boats sum the same waves.

On the shores, a wave comes in every eight seconds, runs up the sand and draws back (`surge` in
`land.gdshaderinc`). It climbs 0.16 m plus 0.38 times the significant height, 1 m at most, after
Stockdon and others (2006) for a beach of 1 in 12. Only the drawing knows of it: boats and swimmers
do not feel it.

A boat is cut into columns, each pushed up by the water it displaces (`game/scripts/boat.gd`).

## Ice (`ice.rs`, `berg.rs`, `game/scripts/ice.gd`)

Both ends of the world are shelves of ice that no boat passes. They end in cliffs of about 25 m and
rise inland, with crevasses along the front. Before them the sea freezes: scattered floes, then a
close pack with lanes of open water, and icebergs that broke off. The waves die down among the
floes, as they do in shallows, and floes ride what is left of them. A swimmer climbs a floe and
walks on it; hulls are pushed out of floes, icebergs and the cliff. The sizes are chosen by eye.

## The curved horizon (`horizon.gd`, `horizon.gdshaderinc`)

Boats go under the horizon hull first, and islands rise summit first. Only the drawing bends: every
shader that places a point lowers it by the square of its distance to the eye of the player over
twice a radius, in the shadow passes too. Movement, collisions and `height()` stay flat. The clouds
hang on the same curve, and their panorama reaches a little below the level of the eye.

The radius is 80 km, chosen by eye and set in `Horizon.radius`. A globe as wide around as the world
would have 5 km, and would hide almost everything. By arithmetic, the horizon lies 520 m from the
eyes of a walker on the beach and 9 km from a summit of 500 m; a hill of 200 m shows above the sea
from 6 km.

Whoever adds a shader calls `sinking()` as `object.gdshader` does. `Horizon.give_room` widens the
box of every node added to the game, so that nothing is left out of the picture where it is drawn
below its true place. A line of sight over some hundreds of meters goes through `Horizon.between`.

## The way around, by latitude (`current.rs`, `belt` in `weather.rs`)

On a sphere the way around shrinks with the cosine of the latitude. Here it is as long everywhere, so
the winds and the currents make up for it: a sailing boat before the steady wind goes 1.45 m/s over the
ground at the equator, and that speed over the cosine elsewhere. The wind of a latitude comes first,
trades of 6 m/s and west winds that grow to 10 m/s; `current.rs` works out the current that is
missing, from the speeds of the boat that the check `round.gd` measures (part `downwind`). Whoever
changes the hull or the sail measures them again. Lows and highs come on top, so a real voyage differs.

There is no current between 29° and 33°, among floes, which lie still, and in water of less than 3 m; it is whole
from 30 m on. `EmbrumeWorld.current(x, z)` gives it for whatever floats: the drag of a hull works
against the water, and swimmers are carried along. The sea shader gets it by rows and draws the lines
of foam from it.

## The cave (`cave.rs` in both crates, `cave.gd`, `cave.gdshader`)

`Cave` describes the hollow by a distance: negative in the air, positive in the rock, in a frame of its own
(along the way in, aside, up). Everything asks that one description: the mesh, the walls that stop people and
the camera, the floor, the daylight. A world with sites (`docs/data.md`) tells the
threshold, and `Cave::find_at` fits the mouth close to it. In an older one `Cave::find` looks on the slope below
the beacon for a place where the ground fits the mouth, enough rock covers the hall, and no water and few trees
are in the way.

- **The ground** stays a height map. `terrain.gdshader` leaves out what `cave_rim` calls open, in the
  shadows too, and `cave.gdshader` leaves out the rock that would stand above the ground.
  Boulders frame the edge, and the trees that would hide the mouth from below are left out.
- **What stands where**: `Landscape.ground_at(place)` and `slant(place)` know the floor of the cave from the
  hill over it. `EmbrumeWorld.height(x, z)` always means the hill; `Landscape.land_at` gives the one of the
  two that an animal stands on.
- **Light**: the share of the sky that comes in is worked out once by spreading it through the hollow, and
  given to the shaders as `cave_light`. A shader calls `daylight()` for it, and `sun_in_cave()`.
- **Inside**, where the open is out of sight, forest, grass, terrain, sea and sun are not drawn.

The red mark on the table is the special place of the northern woods (`sites`). In a world without special
places it is the nearest large island with that climate (`isles.rs`).

## Around the world (`crossing.gd`, `horizon.gdshaderinc`)

The world repeats from west to east. The place of a thing is true when its x lies in
[-WIDTH / 2, WIDTH / 2). Every distance and direction in x goes through `wrap` and `gap`, which
exist in Rust (`grid.rs`), in scripts (`EmbrumeWorld`) and in shaders.

What stands is drawn at its copy nearest to the eye: the ground, the trees and the maps do it by
themselves. When the player is two meters past the seam, `Crossing` moves everything that belongs
there by one WIDTH between two frames: the player, the camera, the boats, their crews and loads.
- Nodes in the group `adrift` are kept at their copy nearest to the player.
- Nodes in the group `crossers` get `cross(by)`, to move the places that they remember.

The waves, the ripples, the weather and the noises of the sea and the clouds fit a whole number of
times around the world, or blend into their other end, so nothing shows at the seam. A new pattern
of the sea or the sky uses `fractal_around` or a texture laid a whole number of times.

For several players, a true place is what is saved and sent. Each machine then keeps every other
player, boat and animal at the copy nearest to its own player (`Crossing.nearest`), so two boats on
either side of the seam lie beside each other on both. `Contacts` works from the gap between two
hulls and gives them opposite forces, the same wherever they are.

## Drawing the forest (`native/godot`)

A worker thread sorts the trees around the camera into one multimesh per model and level: three
meshes, then an impostor out to 3 200 m. Beyond, the terrain takes the colour and the height of
the canopy. Close trees cast their own shadow, the others that of a lighter mesh.

The trunks come with few sides: `rounding.rs` splits the edges of their bark when they load,
where they stray by more than about two pixels from the round shape their normals tell of. The
shaders draw the downhill side of a trunk out to the slope, and lay the bark texture anew every
few decimeters, because its furrows all start and stop at the same height of its tile of half a
meter.
