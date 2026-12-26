//! Which model stands where: pure computations, run on a worker thread.
use std::f32::consts::TAU;
use std::collections::HashSet;
use std::sync::{Arc, RwLock};

use godot::builtin::Vector3;
use rayon::prelude::*;
use embrume_world::climate::Biome;
use embrume_world::grid::{draw, gap, hash};
use embrume_world::pack::{TILE_COUNT, Tree};
use embrume_world::floor::THINGS;
use embrume_world::species::{PLANTS, UNDERGROWTH};

use crate::models::Shape;
use crate::scenery::{Form, Lying, Scenery};
use crate::world::Land;

/// Floats per instance: three rows of the transform, then the custom data.
pub const FLOATS: usize = 16;
/// Distances at which the mesh levels end, in meters. The shaders fade over the last tenth.
pub const LEVELS: [f32; 3] = [9.5, 27.0, 75.0];
/// The same for the small plants.
const SMALL_LEVELS: [f32; 3] = [5.0, 16.0, 60.0];
/// Side of the cells that hold one small plant at most.
const SMALL_CELL: f32 = 0.95;
/// Grasses, reeds and sedges, whose stalks give fibre.
const FIBROUS: &[&str] = &[
    "beach_grass", "reed", "clump_grass", "hair_grass", "feather_grass", "savanna_grass", "wild_barley", "meadow_grass", "fescue",
    "wood_sedge", "cotton_grass",
];
/// Distance at which the largest rocks and trunks are no longer drawn.
const THING_REACH: f32 = 130.0;
/// Trees closer than this are drawn behind the camera too, for their shadows.
const AROUND: f32 = 40.0;

#[derive(Debug, Clone, Copy)]
pub struct View {
    pub eye: Vector3,
    pub forward: Vector3,
    pub quality: f32,
}

impl View {
    /// Whether something at `d` from the eye may be seen.
    fn sees(&self, d: Vector3, margin: f32) -> bool {
        let along = d.x * self.forward.x + d.z * self.forward.z;
        let flat = self.forward.x.hypot(self.forward.z);
        // Looking steeply up or down, every direction may be in the picture.
        flat < 0.6 || along + margin > 0.45 * d.x.hypot(d.z) * flat
    }
}

pub struct Placer {
    land: Arc<Land>,
    pub scenery: Scenery,
    shapes: Vec<Shape>,
    /// First list of each model, the number of its meshes and whether another one casts its
    /// shadow; one more list, for the shadows, follows those of the meshes.
    slots: Vec<(usize, usize, bool)>,
    /// Models by species, from the shortest.
    of_species: Vec<Vec<usize>>,
    /// Cells whose small plant was plucked.
    plucked: RwLock<HashSet<[i32; 2]>>,
}

/// A tuft of grass at hand: its cell, its foot, its kind and its height.
pub struct Tuft {
    pub cell: [i32; 2],
    pub at: Vector3,
    pub key: &'static str,
    pub height: f32,
}

type Lists = Vec<Vec<f32>>;

/// One instance: place, scale, turn about the vertical and custom data.
fn instance(at: [f32; 3], scale: f32, yaw: f32, custom: [f32; 4]) -> [f32; FLOATS] {
    let (s, c) = yaw.sin_cos();
    let (s, c) = (s * scale, c * scale);
    let [x, y, z] = at;
    let [a, b, d, e] = custom;
    [c, 0.0, s, x, 0.0, scale, 0.0, y, -s, 0.0, c, z, a, b, d, e]
}

/// The transform of a thing on the ground, which leans with it.
fn lying(l: &Lying) -> [f32; FLOATS] {
    let (s, c) = l.yaw.sin_cos();
    let flat = Vector3::new(c, 0.0, -s);
    let x = if l.is_log() { l.along } else { (flat - l.up * flat.dot(l.up)).normalized() };
    let (y, z) = (l.up, x.cross(l.up));
    let [x, y, z] = [x, y, z].map(|a| a * l.scale);
    let phase = l.yaw / TAU;
    [x.x, y.x, z.x, l.at.x, x.y, y.y, z.y, l.at.y, x.z, y.z, z.z, l.at.z, phase, (phase * 7.3).fract(), 0.0, 0.0]
}

impl Placer {
    pub fn new(land: Arc<Land>, shapes: Vec<Shape>, meshes: &[(usize, bool)]) -> Self {
        let mut slots = Vec::new();
        let mut next = 0;
        for (n, own) in meshes {
            slots.push((next, *n, *own));
            next += n + 1;
        }
        let mut of_species = vec![Vec::new(); PLANTS.len() + UNDERGROWTH.len() + THINGS.len()];
        for (k, s) in shapes.iter().enumerate() {
            of_species[s.species].push(k);
        }
        for list in &mut of_species {
            list.sort_by(|a: &usize, b: &usize| shapes[*a].height.total_cmp(&shapes[*b].height));
        }
        let first = PLANTS.len() + UNDERGROWTH.len();
        let form = |k: &usize| Form { height: shapes[*k].height, radius: shapes[*k].trunk_radius, half: shapes[*k].half };
        let forms = of_species[first..].iter().map(|list| list.iter().map(form).collect()).collect();
        Self { scenery: Scenery::new(land.clone(), forms), land, shapes, slots, of_species, plucked: RwLock::default() }
    }

    /// Model, scale and turn of a tree: of its species, one of the two closest in height.
    fn resolve(&self, t: &Tree) -> Option<(usize, f32, f32)> {
        let list = self.of_species.get(usize::from(t.species)).filter(|l| !l.is_empty())?;
        let h = f32::from(t.height) * 0.01;
        let miss = |k: usize| (h / self.shapes[k].height).ln().abs();
        let best = (0..list.len()).min_by(|a, b| miss(list[*a]).total_cmp(&miss(list[*b])))?;
        let other = if best > 0 && (best + 1 == list.len() || t.seed & 2 == 0) { best - 1 } else { (best + 1).min(list.len() - 1) };
        let near = miss(list[other]) < miss(list[best]) + 0.25;
        let model = list[if near && t.seed & 1 == 1 { other } else { best }];
        let yaw = f32::from(t.seed) / 256.0 * TAU + f32::from(t.x & 63) * 0.1;
        Some((model, h / self.shapes[model].height, yaw))
    }

    pub fn look(&self, id: usize) -> Option<(usize, f32, f32)> {
        let tree = *self.land.trees.read().ok()?.get(id)?;
        self.resolve(&tree)
    }

    fn standing(&self, tile: usize) -> Vec<(f32, f32, Tree)> {
        let Ok(trees) = self.land.trees.read() else { return Vec::new() };
        let range = self.land.tile(tile);
        trees[range].iter().filter(|t| t.height > 0).map(|t| { let (x, z) = Land::place(tile, t); (x, z, *t) }).collect()
    }

    /// The impostors of a tile, the tallest trees first.
    pub fn tile(&self, tile: usize) -> Vec<f32> {
        debug_assert!(tile < TILE_COUNT);
        let mut trees = self.standing(tile);
        trees.sort_by_key(|(_, _, t)| u16::MAX - t.height);
        trees
            .par_iter()
            .filter_map(|(x, z, t)| {
                let (model, scale, yaw) = self.resolve(t)?;
                let [layer, center, radius] = self.shapes[model].impostor?;
                let y = self.land.height(*x, *z) - 0.05;
                Some(instance([*x, y, *z], scale, yaw, [layer, center, radius, f32::from(t.seed) / 255.0]))
            })
            .flatten_iter()
            .collect()
    }

    /// The instances of every mesh for one view.
    pub fn near(&self, view: &View) -> Lists {
        let count = self.slots.last().map_or(0, |s| s.0 + s.1 + 1);
        let empty = || vec![Vec::new(); count];
        let reach = LEVELS[2] * view.quality;
        let tiles: Vec<usize> = Land::tiles_near(view.eye.x, view.eye.z, reach).collect();
        let mut out = tiles
            .par_iter()
            .map(|tile| {
                let mut lists = empty();
                for (x, z, t) in self.standing(*tile) {
                    self.tree(view, &mut lists, (x, z), &t);
                }
                lists
            })
            .reduce(empty, merge);
        self.undergrowth(view, &mut out);
        self.things(view, &mut out);
        out
    }

    fn tree(&self, view: &View, lists: &mut Lists, (x, z): (f32, f32), t: &Tree) {
        let flat = gap(view.eye.x, x).hypot(z - view.eye.z);
        if flat > LEVELS[2] * view.quality {
            return;
        }
        let y = self.land.height(x, z);
        let d = Vector3::new(x, y, z) - view.eye;
        if flat > AROUND && !view.sees(d, 15.0) {
            return;
        }
        let Some((model, scale, yaw)) = self.resolve(t) else { return };
        let phase = f32::from(t.seed) / 255.0;
        let row = instance([x, y - 0.05, z], scale, yaw, [phase, f32::from(t.z & 255) / 255.0, 0.0, 0.0]);
        self.put(lists, model, &row, flat, &LEVELS.map(|l| l * view.quality));
    }

    /// Files an instance under every level that shows at this distance: two where they fade.
    fn put(&self, lists: &mut Lists, model: usize, row: &[f32; FLOATS], away: f32, ends: &[f32; 3]) {
        let (first, meshes, own) = self.slots[model];
        // The light caster takes over from the finest mesh, up to a last one that casts too.
        let until = if own { ends[2] } else { ends[meshes.clamp(2, 3) - 2] * 0.95 };
        let from = if meshes > 1 { ends[0] * 0.95 } else { ends[2] };
        if away > from && away <= until {
            lists[first + meshes].extend_from_slice(row);
        }
        for k in 0..meshes.min(3) {
            let start = if k == 0 { 0.0 } else { ends[k - 1] * 0.9 };
            // The last mesh serves up to the impostors.
            let end = if k + 1 == meshes.min(3) { ends[2] } else { ends[k] };
            if away >= start && away <= end {
                let mut r = *row;
                r[14] = start;
                r[15] = end;
                lists[first + k].extend_from_slice(&r);
            }
        }
    }

    /// Index in `flora.json` of the model of a thing.
    pub fn model(&self, l: &Lying) -> usize {
        self.of_species[PLANTS.len() + UNDERGROWTH.len() + l.kind][l.which]
    }

    fn things(&self, view: &View, lists: &mut Lists) {
        for plot in self.scenery.near(view.eye.x, view.eye.z, THING_REACH * view.quality) {
            for l in plot.iter() {
                let size = (l.form.half * l.scale).max(l.form.height * l.scale);
                let reach = (30.0 + 55.0 * size).min(THING_REACH) * view.quality;
                let d = l.at - view.eye;
                let away = d.x.hypot(d.z);
                if away > reach || (away > 12.0 && !view.sees(d, 6.0)) {
                    continue;
                }
                let model = self.model(l);
                self.put(lists, model, &lying(l), away, &[0.10 * reach, 0.36 * reach, reach]);
            }
        }
    }

    fn undergrowth(&self, view: &View, lists: &mut Lists) {
        let reach = SMALL_LEVELS[2] * view.quality;
        let Ok(plucked) = self.plucked.read() else { return };
        let n = (reach / SMALL_CELL) as i32;
        let (ci, cj) = ((view.eye.x / SMALL_CELL).floor() as i32, (view.eye.z / SMALL_CELL).floor() as i32);
        for j in cj - n..=cj + n {
            for i in ci - n..=ci + n {
                let (x, z) = Self::foot([i, j]);
                let away = (x - view.eye.x).hypot(z - view.eye.z);
                if away > reach {
                    continue;
                }
                let y = self.land.height(x, z);
                if away > 6.0 && !view.sees(Vector3::new(x, y, z) - view.eye, 3.0) {
                    continue;
                }
                if plucked.contains(&[i, j]) {
                    continue;
                }
                let Some((kind, height)) = self.small(x, z, y, [i, j]) else { continue };
                let list = &self.of_species[PLANTS.len() + kind];
                if list.is_empty() {
                    continue;
                }
                let model = list[hash(i, j, 903) as usize % list.len()];
                // Plants grow out of the ground at the edge of the disc instead of popping up.
                let edge = ((reach - away) / (0.25 * reach)).clamp(0.0, 1.0);
                let scale = height / self.shapes[model].height * edge;
                let row = instance([x, y - 0.02, z], scale, draw(i, j, 904) * TAU, [draw(i, j, 905), draw(i, j, 906), 0.0, 0.0]);
                self.put(lists, model, &row, away, &SMALL_LEVELS.map(|l| l * view.quality));
            }
        }
    }

    /// Foot of the small plant of a cell, on the map.
    fn foot([i, j]: [i32; 2]) -> (f32, f32) {
        ((i as f32 + draw(i, j, 901)) * SMALL_CELL, (j as f32 + draw(i, j, 902)) * SMALL_CELL)
    }

    /// The tufts of fibrous grass on land within `reach` of a place.
    pub fn tufts(&self, at: Vector3, reach: f32) -> Vec<Tuft> {
        let n = (reach / SMALL_CELL).ceil() as i32;
        let (ci, cj) = ((at.x / SMALL_CELL).floor() as i32, (at.z / SMALL_CELL).floor() as i32);
        let tuft = |cell: [i32; 2]| {
            let (x, z) = Self::foot(cell);
            let y = self.land.height(x, z);
            let foot = Vector3::new(x, y, z);
            if y < 0.0 || foot.distance_to(at) > reach || self.plucked.read().is_ok_and(|p| p.contains(&cell)) {
                return None;
            }
            let (kind, height) = self.small(x, z, y, cell)?;
            let key = UNDERGROWTH[kind].key;
            FIBROUS.contains(&key).then_some(Tuft { cell, at: foot, key, height })
        };
        (cj - n..=cj + n).flat_map(|j| (ci - n..=ci + n).map(move |i| [i, j])).filter_map(tuft).collect()
    }

    pub fn pluck(&self, cell: [i32; 2]) {
        if let Ok(mut p) = self.plucked.write() {
            p.insert(cell);
        }
    }

    /// The small plant of a cell, if any, and its height.
    fn small(&self, x: f32, z: f32, y: f32, cell: [i32; 2]) -> Option<(usize, f32)> {
        let at = Land::cell(x, z);
        let [t, m, light, wet] = self.land.ground[at].map(|v| f32::from(v) / 255.0);
        let temperature = -15.0 + 45.0 * t;
        // Nothing in the beds of streams, nor on the shelves of ice and at their foot.
        if wet > 0.99 || self.land.canopy[at][3] == u8::MAX || self.land.is_bare(x, z) {
            return None;
        }
        let dice = draw(cell[0], cell[1], 907);
        let size = 0.7 + 0.6 * draw(cell[0], cell[1], 908);
        // Plants stand in patches some meters wide.
        let patch = embrume_world::grid::fbm(x, z, 9.0, 2, 909) + 0.5;
        let (key, share, height) = if y < 0.0 {
            sea_plant(-y, temperature, dice, patch)?
        } else {
            land_plant(self.land.biome[at], [x, y, z], [m, light], cell, patch)?
        };
        let kind = UNDERGROWTH.iter().position(|u| u.key == key)?;
        // Weeds stay under the troughs of the waves.
        let height = if y < 0.0 { (height * size).min(0.8 * -y - 0.3) } else { height * size };
        (draw(cell[0], cell[1], 910) < share).then_some((kind, height))
    }
}

type Pick = (&'static str, f32, f32);

/// Plant of the sea floor at a depth: key, share of the cells and height.
fn sea_plant(depth: f32, temperature: f32, dice: f32, patch: f32) -> Option<Pick> {
    let warm = temperature > 21.0;
    match depth {
        d if d < 0.8 => None,
        d if warm && d < 18.0 => Some(match dice {
            v if v < 0.35 => ("staghorn_coral", 0.45 * patch, 0.7),
            v if v < 0.6 => ("table_coral", 0.45 * patch, 0.45),
            v if v < 0.8 => ("sea_fan", 0.4 * patch, 0.8),
            _ => ("tube_sponge", 0.35 * patch, 0.45),
        }),
        d if d < 5.0 => Some(("seagrass", 0.55 * patch, 0.6)),
        // Giant kelp needs cool water.
        d if temperature < 15.0 && d < 22.0 => Some(("kelp", 0.05 * patch, (d * 0.95).max(3.0))),
        d if d < 12.0 => Some(("sargassum", 0.25 * patch, 0.9)),
        _ => None,
    }
}

/// What may grow on land in a place: key, weight and height in meters.
type Choice = (&'static str, f32, f32);

/// The plants of a biome in the open and in the shade, chosen by eye, and the share of the
/// cells they take where they are thickest.
fn growing(biome: Biome, y: f32, [moisture, light]: [f32; 2]) -> (&'static [Choice], f32) {
    let open = light > 0.5;
    match biome {
        Biome::Beach => (&[("beach_grass", 1.0, 0.8)], if y > 1.6 { 0.7 } else { 0.0 }),
        _ if y < 2.6 && y > 1.6 => (&[("beach_grass", 1.0, 0.75)], 0.5),
        _ if y < 2.0 => (&[], 0.0),
        Biome::Tundra | Biome::Snow | Biome::Rock if moisture > 0.55 => {
            (&[("cotton_grass", 1.0, 0.35), ("heather", 0.8, 0.28), ("fescue", 0.7, 0.25), ("heath", 0.5, 0.25)], 0.6)
        }
        Biome::Tundra | Biome::Snow | Biome::Rock => (&[("heather", 1.0, 0.28), ("fescue", 1.0, 0.25), ("heath", 0.7, 0.25)], 0.45),
        Biome::Wetland => (
            &[("reed", 1.6, 2.0), ("cotton_grass", 0.5, 0.45), ("clump_grass", 0.8, 1.1), ("buttercup", 0.4, 0.5), ("wood_sedge", 0.4, 0.5)],
            0.85,
        ),
        Biome::Steppe => (&[("feather_grass", 1.4, 0.65), ("fescue", 1.0, 0.4), ("wild_barley", 0.7, 0.5), ("poppy", 0.5, 0.45), ("oxeye_daisy", 0.3, 0.45), ("heath", 0.2, 0.4)], 0.75),
        Biome::Savanna => (&[("savanna_grass", 1.8, 1.1), ("clump_grass", 0.6, 0.75), ("heath", 0.2, 0.5)], 0.6),
        Biome::Mediterranean if open => (
            &[("lavender", 1.0, 0.55), ("poppy", 0.6, 0.5), ("wild_barley", 0.8, 0.5), ("feather_grass", 0.4, 0.6), ("heath", 0.7, 0.6)],
            0.5,
        ),
        Biome::Mediterranean => (&[("heath", 1.0, 0.6), ("fescue", 0.8, 0.35), ("perennial", 0.6, 0.5)], 0.35),
        Biome::TropicalDryForest | Biome::TropicalRainforest if open => {
            (&[("lantana", 1.0, 1.1), ("savanna_grass", 0.5, 0.9), ("perennial", 0.6, 0.6), ("heliconia", 0.4, 1.5)], 0.45)
        }
        Biome::TropicalDryForest | Biome::TropicalRainforest => (&[("heliconia", 0.8, 1.7), ("fern", 1.2, 0.8), ("herb", 0.8, 0.4)], 0.5),
        Biome::Boreal if open => (
            &[
                ("fireweed", 0.8, 1.1), ("hair_grass", 1.2, 0.7), ("heather", 0.8, 0.35), ("meadow_grass", 0.8, 0.3),
                ("cotton_grass", 0.2, 0.4), ("buttercup", 0.7, 0.5), ("oxeye_daisy", 0.5, 0.5), ("cow_parsley", 0.4, 0.9),
            ],
            0.8,
        ),
        Biome::Boreal => {
            (&[("fern", 1.0, 0.55), ("heath", 0.8, 0.3), ("stitchwort", 0.5, 0.22), ("lily_of_the_valley", 0.4, 0.2), ("hair_grass", 0.5, 0.5)], 0.45)
        }
        // Few of these woods are open: what is half in the light counts too.
        _ if light > 0.36 => (
            &[
                ("meadow_grass", 1.2, 0.3), ("hair_grass", 0.9, 0.75), ("fescue", 0.6, 0.4), ("wild_barley", 0.4, 0.5),
                ("oxeye_daisy", 0.8, 0.55), ("buttercup", 0.7, 0.5), ("dandelion", 0.5, 0.2), ("cow_parsley", 0.5, 0.95),
                ("poppy", 0.3, 0.5), ("fireweed", 0.2, 1.1),
            ],
            0.8,
        ),
        // The stitchwort is the summer host of the rust that makes the witches' brooms of firs.
        _ => (
            &[
                ("fern", 1.4, 0.7), ("wood_sedge", 0.8, 0.4), ("wood_anemone", 0.6, 0.16), ("bluebell", 0.7, 0.35),
                ("lily_of_the_valley", 0.4, 0.2), ("stitchwort", 0.5, 0.25), ("foxglove", 0.25, 1.1), ("herb", 0.4, 0.3),
            ],
            0.5,
        ),
    }
}

/// Plant of the land at a place. Each kind has drifts of its own some meters wide, which
/// overlap at their edges.
fn land_plant(biome: u8, [x, y, z]: [f32; 3], ground: [f32; 2], cell: [i32; 2], patch: f32) -> Option<Pick> {
    let (choices, share) = growing(*Biome::ALL.get(usize::from(biome))?, y, ground);
    let score = |k: usize, (_, weight, _): &Choice| {
        let drift = embrume_world::grid::fbm(x, z, 13.0, 2, 920 + k as u32);
        weight.ln() + 5.0 * drift + 0.8 * draw(cell[0], cell[1], 940 + k as u32)
    };
    let best = choices.iter().enumerate().map(|(k, c)| (score(k, c), c)).max_by(|a, b| a.0.total_cmp(&b.0))?.1;
    Some((best.0, share * (0.35 + patch).min(1.0), best.2))
}

fn merge(mut a: Lists, b: Lists) -> Lists {
    for (x, y) in a.iter_mut().zip(b) {
        if x.is_empty() { *x = y } else { x.extend(y) }
    }
    a
}
