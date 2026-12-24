# How the world is made

Generation runs once, in `native/world`; the weather and the sea run while you play, in the
same crate. The game itself is in `game/`, and `native/godot` joins the two.

## Land (`terrain.rs`, `water.rs`)

1. Blocks of crust rise: one large island off the centre, middle ones on a ring, small ones.
2. Rivers erode them by the stream power law, solved implicitly (Braun and Willett 2013) on the
   drainage of a priority flood (Barnes et al. 2014), as Cordonnier et al. (2016) do.
3. The land is drowned to its share of the map, which leaves rias, straits and skerries.
4. Slopes are brought under what their rock holds, from about 30° in soft rock to 57° in cliffs.
5. Streams, valley floors and beaches are cut into the final map of 4 m samples.

## Climate (`climate.rs`)

The latitude goes from 74° N to 11° N down the map. Temperature falls with latitude and height.
West winds in the north and trades in the south bring rain, which relief wrings out on one side
and withholds on the other. Biomes follow Whittaker's diagram, with the tree line of Köppen.

This squeeze is the one great liberty: 16 km stand for 7 000, and heights cool the air as if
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
levels of detail. Each starts from a preset of Arbrume, except the Norway spruce, whose species file
is in `native/world/species`. `species.rs` adds roots that show and a trunk that spreads into them
to most trees, witches' brooms to silver firs and mistletoe to black poplars. The small plants of the ground and of the sea floor are grown the same way,
but the game scatters them around you.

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

## Weather and sky (`weather.rs`, `sky.gdshader`, `clouds.gdshader`)

Everything is a function of the seed and the hour. Pressure systems drift east, and west in the trades. The wind follows
their gradient; clouds, rain and a cold front follow the lows, fog the calm and damp air. The
systems are as small as the map, so a depression passes in about a day.

The sky scatters sunlight once in air and haze. The clouds are shaped by that same weather map, so
a front can be seen coming, and their shadow falls on land, forest and sea. They are marched
through on panoramas of the sky, a strip per frame (`clouds.gd`); the sky moves the last two with
the wind and fades from one to the other, which keeps the clouds from flickering.

## Sea (`sea.rs`, `sea.gdshader`)

Sixty waves have fixed directions and lengths. Their heights relax towards the JONSWAP spectrum
of the wind, so a swell outlives its storm. The shader and the boats sum the same waves.

A boat is cut into columns, each pushed up by the water it displaces (`game/scripts/boat.gd`).

## Drawing the forest (`native/godot`)

A worker thread sorts the trees around the camera into one multimesh per model and level: three
meshes, then an impostor out to 3 200 m. Beyond, the terrain takes the colour and the height of
the canopy. Close trees cast their own shadow, the others that of a lighter mesh.

The trunks come with few sides: `rounding.rs` splits the edges of their bark when they load,
where they stray by more than about two pixels from the round shape their normals tell of. The
shaders draw the downhill side of a trunk out to the slope, and lay the bark texture anew every
few decimeters, because its furrows all start and stop at the same height of its tile of half a
meter.
