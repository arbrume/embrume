//! A generated world in memory, and its questions: heights, climate, streams, trees.
use std::path::{Path, PathBuf};
use std::sync::{Arc, RwLock};

use godot::classes::{Image, image};
use godot::prelude::*;
use embrume_world::climate::{Biome, latitude, seasonality};
use embrume_world::crags::Crags;
use embrume_world::grid::{DEPTH, Grid, WIDTH, cell_of, gap, smoothstep, wrap};
use embrume_world::pack::{CLIFFS, MAP_CELLS, MAPS, Meta, PACK, TEMPERATURE, TILE, TILES, Tree, read_trees};

use crate::cave::Clearing;
use crate::edges;

/// What the threads share of a world.
pub struct Land {
    pub meta: Meta,
    pub heights: Grid,
    /// Temperature, moisture, light and wetness.
    pub ground: Vec<[u8; 4]>,
    pub biome: Vec<u8>,
    pub canopy: Vec<[u8; 4]>,
    pub first: Vec<u32>,
    /// The trees by tile; a felled tree has no height.
    pub trees: RwLock<Vec<Tree>>,
    /// Ground kept clear of plants and rocks: the mouth of the cave.
    pub bare: RwLock<Option<Clearing>>,
    /// The cliffs of the first island; a world made before them has none.
    pub crags: Option<Crags>,
    /// Hash of the heights and of the trees: a saved game only fits the world it was made in.
    pub mark: u64,
}

/// FNV-1a over words of eight bytes.
fn mark(bytes: &[u8], start: u64) -> u64 {
    let word = |c: &[u8]| c.iter().fold(0_u64, |w, b| w << 8 | u64::from(*b));
    bytes.chunks(8).fold(start, |h, c| (h ^ word(c)).wrapping_mul(0x0100_0000_01b3))
}

/// How far to the left and to the right of each point of a stream its water is drawn.
fn shores(heights: &Grid, line: &[[f32; 4]]) -> Vec<[f32; 2]> {
    let across = |k: usize, sign: f32| {
        let (p, from, to) = (line[k], line[k.saturating_sub(1)], line[(k + 1).min(line.len() - 1)]);
        let (dx, dz) = (to[0] - from[0], to[2] - from[2]);
        let long = dx.hypot(dz).max(0.01);
        let dry = |off: f32| heights.sample_cubic(p[0] - dz / long * off * sign, p[2] + dx / long * off * sign) > p[1] + 0.03;
        let half = p[3] * 0.5;
        // 0.8 m into the bank, so that the ground draws the edge; where no bank rises, 0.8 m past the nominal width.
        (0..14).map(|s| half + 0.5 * s as f32).find(|off| dry(*off) && dry(*off + 0.8)).unwrap_or(half) + 0.8
    };
    (0..line.len()).map(|k| [across(k, -1.0), across(k, 1.0)]).collect()
}

/// Takes away the trees that stand in the water of the streams. They keep their index with no
/// height, so saved games still fit.
fn clear_streams(trees: &mut [Tree], first: &[u32], heights: &Grid, streams: &[Vec<[f32; 4]>]) {
    /// Room between a trunk and the drawn water, in meters, chosen by eye.
    const ROOM: f32 = 0.6;
    for line in streams {
        let shores = shores(heights, line);
        for (pair, wide) in line.windows(2).zip(shores.windows(2)) {
            let (a, b) = (pair[0], pair[1]);
            let (dx, dz) = (b[0] - a[0], b[2] - a[2]);
            let reach = wide.iter().flatten().fold(0.0_f32, |m, w| m.max(*w)) + ROOM;
            let (x, z) = (a[0] + dx * 0.5, a[2] + dz * 0.5);
            for tile in Land::tiles_near(x, z, dx.hypot(dz) * 0.5 + reach) {
                for tree in &mut trees[first[tile] as usize..first[tile + 1] as usize] {
                    let (u, v) = Land::place(tile, tree);
                    let (px, pz) = (gap(a[0], u), v - a[2]);
                    let t = ((px * dx + pz * dz) / (dx * dx + dz * dz).max(0.01)).clamp(0.0, 1.0);
                    let side = usize::from(pz * dx > px * dz);
                    if (px - dx * t).hypot(pz - dz * t) < wide[0][side] + (wide[1][side] - wide[0][side]) * t + ROOM {
                        tree.height = 0;
                    }
                }
            }
        }
    }
}

impl Land {
    fn open(folder: &Path) -> Result<Self, Box<dyn std::error::Error>> {
        let read = |name: &str| std::fs::read(folder.join(name)).map_err(|e| format!("{name}: {e}"));
        let meta: Meta = serde_json::from_slice(&read("world.json")?)?;
        let heights = Grid { n: meta.height_samples, v: bytemuck::pod_collect_to_vec(&read("heights.bin")?) };
        let crags = if folder.join(CLIFFS).exists() { Some(Crags::read(&read(CLIFFS)?)?) } else { None };
        let (ground, biome, canopy) = (read("ground.bin")?, read("biome.bin")?, read("canopy.bin")?);
        let sizes = [heights.v.len(), ground.len(), canopy.len(), biome.len()];
        if (meta.width, meta.depth) != (WIDTH, DEPTH) || sizes != [heights.n * heights.n / 2, 4 * MAP_CELLS, 4 * MAP_CELLS, MAP_CELLS] {
            return Err("the world or one of its maps has the wrong size".into());
        }
        let (first, mut trees) = read_trees(&folder.join("trees.bin"))?;
        let mark = mark(bytemuck::cast_slice(&trees), mark(bytemuck::cast_slice(&heights.v), 0xcbf2_9ce4_8422_2325));
        let ground: Vec<[u8; 4]> = bytemuck::pod_collect_to_vec(&ground);
        edges::soften(&mut trees, &first, &heights, &ground);
        clear_streams(&mut trees, &first, &heights, &meta.streams);
        Ok(Self {
            mark,
            meta,
            heights,
            ground,
            biome,
            canopy: bytemuck::pod_collect_to_vec(&canopy),
            first,
            trees: RwLock::new(trees),
            bare: RwLock::default(),
            crags,
        })
    }

    /// The ground, as one sees it from above.
    pub fn height(&self, x: f32, z: f32) -> f32 {
        self.crags.as_ref().and_then(|c| c.height(x, z)).unwrap_or_else(|| self.heights.sample_cubic(x, z))
    }

    /// The bed of the sea and the sand, also in the caves of the cliffs.
    pub fn bed(&self, x: f32, z: f32) -> f32 {
        self.crags.as_ref().and_then(|c| c.bed(x, z)).unwrap_or_else(|| self.heights.sample_cubic(x, z))
    }

    pub fn normal(&self, x: f32, z: f32) -> Vector3 {
        let g = 1.0;
        let dx = self.height(x + g, z) - self.height(x - g, z);
        let dz = self.height(x, z + g) - self.height(x, z - g);
        Vector3::new(-dx, 2.0 * g, -dz).normalized()
    }

    pub fn cell(x: f32, z: f32) -> usize {
        cell_of(x, z, MAPS)
    }

    /// Depth of the sea as the waves feel it: among the floes they die down as in shallows. As
    /// `felt_depth` in the shaders.
    pub fn felt_depth(&self, x: f32, z: f32) -> f32 {
        (-self.bed(x, z)).max(0.0) * (1.0 - 0.998 * smoothstep(0.15, 0.7, self.pack(x, z)))
    }

    /// Current towards the east: whole in the open sea, none where the floes that lie still begin.
    pub fn current(&self, x: f32, z: f32) -> f32 {
        embrume_world::current::at(z, -self.bed(x, z)) * (1.0 - smoothstep(0.02, 0.2, self.pack(x, z)))
    }

    /// Share of floes, as `pack` in the shaders.
    fn pack(&self, x: f32, z: f32) -> f32 {
        if z.abs() < 5000.0 {
            return 0.0;
        }
        let cell = WIDTH / MAPS as f32;
        let (u, v) = (x / cell - 0.5, (z / cell - 0.5).clamp(-0.25 * MAPS as f32, 0.25 * MAPS as f32 - 1.0));
        let (s, t) = (u - u.floor(), v - v.floor());
        let at = |i: f32, j: f32| f32::from(self.canopy[cell_of((u.floor() + i + 0.5) * cell, (v.floor() + j + 0.5) * cell, MAPS)][3]);
        let ice = (at(0.0, 0.0) * (1.0 - s) + at(1.0, 0.0) * s) * (1.0 - t) + (at(0.0, 1.0) * (1.0 - s) + at(1.0, 1.0) * s) * t;
        ice / PACK
    }

    /// Whether nothing may grow or lie at a place.
    pub fn is_bare(&self, x: f32, z: f32) -> bool {
        self.crags.as_ref().is_some_and(|c| c.is_bare(x, z)) || self.bare.read().is_ok_and(|b| b.as_ref().is_some_and(|b| b.holds(x, z)))
    }

    /// Range of the trees of a tile.
    pub fn tile(&self, tile: usize) -> std::ops::Range<usize> {
        self.first[tile] as usize..self.first[tile + 1] as usize
    }

    /// Place of a tree of a tile, from the center of the map.
    pub fn place(tile: usize, t: &Tree) -> (f32, f32) {
        let at = |k: usize, v: u16| (k as f32 + f32::from(v) / 65536.0) * TILE;
        (at(tile % TILES, t.x) - WIDTH * 0.5, at(tile / TILES, t.z) - DEPTH * 0.5)
    }

    /// Tiles that a disc touches, also across the seam.
    pub fn tiles_near(x: f32, z: f32, radius: f32) -> impl Iterator<Item = usize> {
        let row = |v: f32| (((v + DEPTH * 0.5) / TILE).floor().max(0.0) as usize).min(TILES / 2 - 1);
        let column = |v: f32| ((v + WIDTH * 0.5) / TILE).floor() as i32;
        let (i0, j0, j1) = (column(x - radius), row(z - radius), row(z + radius));
        let i1 = column(x + radius).min(i0 + TILES as i32 - 1);
        (j0..=j1).flat_map(move |j| (i0..=i1).map(move |i| j * TILES + i.rem_euclid(TILES as i32) as usize))
    }
}

/// The world, for the scripts.
#[derive(GodotClass)]
#[class(init, base = RefCounted)]
pub struct EmbrumeWorld {
    land: Option<Arc<Land>>,
    folder: PathBuf,
}

impl EmbrumeWorld {
    pub fn land(&self) -> Option<Arc<Land>> {
        self.land.clone()
    }
}

#[godot_api]
impl EmbrumeWorld {
    /// Loads the world of a folder; false, with an error in the console, when it cannot.
    #[func]
    fn open(&mut self, folder: GString) -> bool {
        self.folder = PathBuf::from(folder.to_string());
        match Land::open(&self.folder) {
            Ok(land) => {
                self.land = Some(Arc::new(land));
                true
            }
            Err(e) => {
                godot_error!("{}: {e}", self.folder.display());
                false
            }
        }
    }

    #[func]
    fn seed(&self) -> i64 {
        self.land.as_ref().map_or(0, |l| i64::from(l.meta.seed))
    }

    /// Name of this very world: its seed and a hash of its land and trees.
    #[func]
    fn mark(&self) -> GString {
        self.land.as_ref().map_or_else(GString::new, |l| GString::from(&format!("{}-{:016x}", l.meta.seed, l.mark)))
    }

    #[func]
    fn height(&self, x: f32, z: f32) -> f32 {
        self.land.as_ref().map_or(0.0, |l| l.height(x, z))
    }

    /// The bed of the sea and the sand, also in the caves of the cliffs, where `height` is their roof.
    #[func]
    fn bed(&self, x: f32, z: f32) -> f32 {
        self.land.as_ref().map_or(0.0, |l| l.bed(x, z))
    }

    /// Where the game begins, or nothing in a world without cliffs.
    #[func]
    fn start(&self) -> Variant {
        let start = self.land.as_ref().and_then(|l| l.meta.start);
        start.map_or_else(Variant::nil, |p| Vector3::from_array(p).to_variant())
    }

    /// Depth of the sea as the waves feel it, less than the true one among floes; 0 on land.
    #[func]
    fn felt_depth(&self, x: f32, z: f32) -> f32 {
        self.land.as_ref().map_or(0.0, |l| l.felt_depth(x, z))
    }

    /// Whether the ground is kept clear, as in the mouth of the cave.
    #[func]
    fn bare(&self, x: f32, z: f32) -> bool {
        self.land.as_ref().is_some_and(|l| l.is_bare(x, z))
    }

    #[func]
    fn normal(&self, x: f32, z: f32) -> Vector3 {
        self.land.as_ref().map_or(Vector3::UP, |l| l.normal(x, z))
    }

    /// Code of the biome (`embrume_world::climate::Biome`).
    #[func]
    fn biome(&self, x: f32, z: f32) -> i32 {
        self.land.as_ref().map_or(0, |l| i32::from(l.biome[Land::cell(x, z)]))
    }

    /// Mean yearly temperature, moisture index, light under the trees, wetness index.
    #[func]
    fn ground(&self, x: f32, z: f32) -> Vector4 {
        let Some(l) = &self.land else { return Vector4::ZERO };
        let [t, m, light, w] = l.ground[Land::cell(x, z)].map(|v| f32::from(v) / 255.0);
        Vector4::new(TEMPERATURE[0] + t * (TEMPERATURE[1] - TEMPERATURE[0]), m, light, w * 20.0)
    }

    /// Current of the sea at a place, in meters per second towards the east; it dies among the
    /// floes and in shallows.
    #[func]
    fn current(&self, x: f32, z: f32) -> f32 {
        self.land.as_ref().map_or(0.0, |l| l.current(x, z))
    }

    /// Current of the open sea on rows from the north to the south edge of the world, for the shader.
    #[func]
    fn currents(rows: i32) -> PackedFloat32Array {
        let z = |k: i32| (k as f32 / (rows - 1) as f32 - 0.5) * DEPTH;
        (0..rows).map(|k| embrume_world::current::at(z(k), f32::MAX)).collect()
    }

    /// Way around the world and from north to south, in meters.
    #[func]
    fn size() -> Vector2 {
        Vector2::new(WIDTH, DEPTH)
    }

    /// The same place with x in the range of the world, which repeats from west to east.
    #[func]
    fn wrap(x: f32) -> f32 {
        wrap(x)
    }

    /// Shortest way from `a` to `b` in x, positive towards the east.
    #[func]
    fn gap(a: f32, b: f32) -> f32 {
        gap(a, b)
    }

    /// Fall of temperature with altitude, in degrees Celsius per meter.
    #[func]
    fn lapse() -> f32 {
        embrume_world::climate::LAPSE
    }

    /// Latitude, in degrees, and half the yearly range of temperature.
    #[func]
    fn latitude(&self, z: f32) -> Vector2 {
        let l = latitude(z);
        Vector2::new(l, seasonality(l))
    }

    /// The height map, one float per texel.
    #[func]
    fn height_image(&self) -> Option<Gd<Image>> {
        let l = self.land.as_ref()?;
        let bytes = PackedByteArray::from(bytemuck::cast_slice::<f32, u8>(&l.heights.v));
        let n = l.heights.n as i32;
        Image::create_from_data(n, n / 2, false, image::Format::RF, &bytes)
    }

    /// Temperature, moisture, light and wetness as an RGBA image.
    #[func]
    fn ground_image(&self) -> Option<Gd<Image>> {
        Self::map(&self.land.as_ref()?.ground)
    }

    /// Height of the canopy (0.25 m), cover, most common species + 1.
    #[func]
    fn canopy_image(&self) -> Option<Gd<Image>> {
        Self::map(&self.land.as_ref()?.canopy)
    }

    fn map(texels: &[[u8; 4]]) -> Option<Gd<Image>> {
        let bytes = PackedByteArray::from(bytemuck::cast_slice::<[u8; 4], u8>(texels));
        Image::create_from_data(MAPS as i32, MAPS as i32 / 2, false, image::Format::RGBA8, &bytes)
    }

    /// Codes of the biomes, one byte per texel.
    #[func]
    fn biome_image(&self) -> Option<Gd<Image>> {
        let bytes = PackedByteArray::from(self.land.as_ref()?.biome.as_slice());
        Image::create_from_data(MAPS as i32, MAPS as i32 / 2, false, image::Format::R8, &bytes)
    }

    /// The chart of the islands: biomes under a hill shade, 2048 x 1024 texels.
    #[func]
    fn map_image(&self) -> Option<Gd<Image>> {
        let l = self.land.as_ref()?;
        let small = l.heights.reduced(l.heights.n / 2048);
        let k = MAPS / 2048;
        let texels = embrume_world::image::shaded(&small, |c| {
            let code = l.biome[(c / 2048) * k * MAPS + (c % 2048) * k];
            Biome::ALL.get(usize::from(code)).map_or([0.5; 3], |b| b.color())
        });
        let bytes: PackedByteArray = texels.iter().flatten().copied().collect();
        Image::create_from_data(2048, 1024, false, image::Format::RGB8, &bytes)
    }

    /// The streams, each a line of (x, level, z, width).
    #[func]
    fn streams(&self) -> Array<PackedVector4Array> {
        let lines = self.land.iter().flat_map(|l| &l.meta.streams);
        lines.map(|s| s.iter().map(|p| Vector4::new(p[0], p[1], p[2], p[3])).collect()).collect()
    }

    /// How far to the left and to the right of each point of a stream its water is drawn.
    #[func]
    fn shores(&self, line: PackedVector4Array) -> PackedVector2Array {
        let Some(land) = &self.land else { return PackedVector2Array::new() };
        let points: Vec<[f32; 4]> = line.as_slice().iter().map(|p| [p.x, p.y, p.z, p.w]).collect();
        shores(&land.heights, &points).iter().map(|w| Vector2::new(w[0], w[1])).collect()
    }

    /// The special places, one on each main island (`docs/data.md`).
    #[func]
    fn sites(&self) -> Array<VarDictionary> {
        let on = |p: [f32; 3]| Vector3::new(p[0], p[1], p[2]);
        let all = self.land.iter().flat_map(|l| &l.meta.sites);
        all.map(|s| {
            let mut out = VarDictionary::new();
            out.set("id", s.id.as_str());
            out.set("form", s.form.as_str());
            out.set("climate", s.climate.as_str());
            out.set("place", on(s.place));
            out.set("direction", Vector3::new(s.toward[0], 0.0, s.toward[1]));
            out.set("beach", on(s.beach));
            out.set("mark", on(s.mark));
            out.set("tall", s.tall);
            out
        })
        .collect()
    }

    /// Name, height, diameter and wood densities of a species.
    #[func]
    fn species(&self, index: i32) -> VarDictionary {
        let mut out = VarDictionary::new();
        if let Some(s) = self.land.as_ref().and_then(|l| l.meta.species.get(index as usize)) {
            out.set("key", s.key.as_str());
            out.set("name", s.name.as_str());
            out.set("latin", s.latin.as_str());
            out.set("height", s.height);
            out.set("dbh", s.dbh);
            out.set("green", s.green);
            out.set("dry", s.dry);
        }
        out
    }

    /// Standing trees within `radius`, at their copy nearest to the place: (x, z, height, id) each.
    #[func]
    pub fn trees_near(&self, x: f32, z: f32, radius: f32) -> PackedVector4Array {
        let Some(l) = &self.land else { return PackedVector4Array::new() };
        let Ok(trees) = l.trees.read() else { return PackedVector4Array::new() };
        let mut out = PackedVector4Array::new();
        for tile in Land::tiles_near(x, z, radius) {
            for k in l.tile(tile).filter(|k| trees[*k].height > 0) {
                let (a, b) = Land::place(tile, &trees[k]);
                if gap(x, a).hypot(b - z) < radius {
                    // An id fits a float exactly up to 16.7 million trees.
                    out.push(Vector4::new(x + gap(x, a), b, f32::from(trees[k].height) * 0.01, k as f32));
                }
            }
        }
        out
    }

    #[func]
    fn tree_species(&self, id: i64) -> i32 {
        let trees = self.land.as_ref().and_then(|l| l.trees.read().ok());
        trees.and_then(|t| t.get(id as usize).map(|t| i32::from(t.species))).unwrap_or(-1)
    }
}

impl EmbrumeWorld {
    /// Fells a tree; returns the tile it stood on.
    pub fn remove(&self, id: usize) -> Option<usize> {
        let l = self.land.as_ref()?;
        let mut trees = l.trees.write().ok()?;
        trees.get_mut(id)?.height = 0;
        Some(l.first.partition_point(|f| *f as usize <= id) - 1)
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use embrume_world::pack::TILE_COUNT;

    #[test]
    fn no_tree_stands_in_a_stream_wider_than_its_line() {
        // A stream 4 m wide along x = 100, whose banks rise farther out, that in the east the farthest.
        let heights = Grid::from_fn(8192, |x, _| if x < 95.0 || x > 108.0 { 12.0 } else { 9.0 });
        let line = vec![[100.0, 10.0, 60.0, 4.0], [100.0, 10.0, 90.0, 4.0], [100.0, 10.0, 120.0, 4.0]];
        let wide = shores(&heights, &line)[1];
        assert!(wide[0] > 6.0 && wide[1] > 3.0 && wide[0] > wide[1], "{wide:?}");
        let (home, mut trees, mut first) = (TILES * TILES / 4 + TILES / 2, Vec::new(), vec![0_u32]);
        for tile in 0..TILE_COUNT {
            if tile == home {
                trees.extend((0..256_u32).map(|k| Tree { x: (k * 256) as u16, z: (90.0 / TILE * 65536.0) as u16, height: 900, species: 0, seed: 0 }));
            }
            first.push(trees.len() as u32);
        }
        clear_streams(&mut trees, &first, &heights, &[line]);
        for tree in &trees {
            let x = Land::place(home, tree).0 - 100.0;
            let wet = x > -wide[1] && x < wide[0];
            assert!(!wet || tree.height == 0, "a tree in the water, {x} m from the middle");
            assert!((-wide[1] - 1.0..wide[0] + 1.0).contains(&x) || tree.height == 900, "no tree on the bank, {x} m from the middle");
        }
    }
}
