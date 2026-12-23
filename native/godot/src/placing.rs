//! Which model stands where: pure computations, run on a worker thread.
use std::f32::consts::TAU;
use std::sync::Arc;

use godot::builtin::Vector3;
use rayon::prelude::*;
use embrume_world::climate::Biome;
use embrume_world::grid::{draw, hash};
use embrume_world::pack::{TILES, Tree};
use embrume_world::species::{PLANTS, UNDERGROWTH};

use crate::models::Shape;
use crate::world::Land;

/// Floats per instance: three rows of the transform, then the custom data.
pub const FLOATS: usize = 16;
/// Distances at which the mesh levels end, in meters. The shaders fade over the last tenth.
pub const LEVELS: [f32; 3] = [9.5, 27.0, 75.0];
/// The same for the small plants.
const SMALL_LEVELS: [f32; 3] = [5.0, 16.0, 60.0];
/// Side of the cells that hold one small plant at most.
const SMALL_CELL: f32 = 1.3;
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
    shapes: Vec<Shape>,
    /// First list of each model, the number of its meshes and whether another one casts its
    /// shadow; one more list, for the shadows, follows those of the meshes.
    slots: Vec<(usize, usize, bool)>,
    /// Models by species, from the shortest.
    of_species: Vec<Vec<usize>>,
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

impl Placer {
    pub fn new(land: Arc<Land>, shapes: Vec<Shape>, meshes: &[(usize, bool)]) -> Self {
        let mut slots = Vec::new();
        let mut next = 0;
        for (n, own) in meshes {
            slots.push((next, *n, *own));
            next += n + 1;
        }
        let mut of_species = vec![Vec::new(); PLANTS.len() + UNDERGROWTH.len()];
        for (k, s) in shapes.iter().enumerate() {
            of_species[s.species].push(k);
        }
        for list in &mut of_species {
            list.sort_by(|a: &usize, b: &usize| shapes[*a].height.total_cmp(&shapes[*b].height));
        }
        Self { land, shapes, slots, of_species }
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
        debug_assert!(tile < TILES * TILES);
        self.standing(tile)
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
        out
    }

    fn tree(&self, view: &View, lists: &mut Lists, (x, z): (f32, f32), t: &Tree) {
        let flat = (x - view.eye.x).hypot(z - view.eye.z);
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

    fn undergrowth(&self, view: &View, lists: &mut Lists) {
        let reach = SMALL_LEVELS[2] * view.quality;
        let n = (reach / SMALL_CELL) as i32;
        let (ci, cj) = ((view.eye.x / SMALL_CELL).floor() as i32, (view.eye.z / SMALL_CELL).floor() as i32);
        for j in cj - n..=cj + n {
            for i in ci - n..=ci + n {
                let x = (i as f32 + draw(i, j, 901)) * SMALL_CELL;
                let z = (j as f32 + draw(i, j, 902)) * SMALL_CELL;
                let away = (x - view.eye.x).hypot(z - view.eye.z);
                if away > reach {
                    continue;
                }
                let y = self.land.height(x, z);
                if away > 6.0 && !view.sees(Vector3::new(x, y, z) - view.eye, 3.0) {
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

    /// The small plant of a cell, if any, and its height.
    fn small(&self, x: f32, z: f32, y: f32, cell: [i32; 2]) -> Option<(usize, f32)> {
        let at = Land::cell(x, z);
        let [t, m, light, wet] = self.land.ground[at].map(|v| f32::from(v) / 255.0);
        let temperature = -15.0 + 45.0 * t;
        if wet > 0.99 {
            return None;
        }
        let dice = draw(cell[0], cell[1], 907);
        let size = 0.7 + 0.6 * draw(cell[0], cell[1], 908);
        // Plants stand in patches some meters wide.
        let patch = embrume_world::grid::fbm(x / 9.0, z / 9.0, 2, 909) + 0.5;
        let (key, share, height) = if y < 0.0 {
            sea_plant(-y, temperature, dice, patch)?
        } else {
            land_plant(self.land.biome[at], y, [m, light], dice, patch)?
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

fn land_plant(biome: u8, y: f32, [moisture, light]: [f32; 2], dice: f32, patch: f32) -> Option<Pick> {
    if y < 2.0 {
        return None;
    }
    let is = |b: Biome| biome == b as u8;
    let open = light > 0.5;
    if is(Biome::Tundra) || is(Biome::Snow) {
        return Some(if dice < 0.5 { ("heath", 0.35 * patch, 0.25) } else { ("clump_grass", 0.25 * patch, 0.3) });
    }
    if is(Biome::Wetland) {
        return Some(if dice < 0.75 { ("clump_grass", 0.8 * patch, 1.25) } else { ("perennial", 0.6 * patch, 0.9) });
    }
    if is(Biome::Steppe) || is(Biome::Savanna) {
        return Some(if dice < 0.8 { ("clump_grass", 0.45 * patch, 0.75) } else { ("heath", 0.15 * patch, 0.5) });
    }
    if is(Biome::Mediterranean) {
        return Some(if dice < 0.5 { ("heath", 0.3 * patch, 0.6) } else { ("perennial", 0.25 * patch, 0.5) });
    }
    if !open && moisture > 0.45 {
        return Some(if dice < 0.7 { ("fern", 0.5 * patch, 0.7) } else { ("herb", 0.35 * patch, 0.35) });
    }
    Some(match dice {
        v if v < 0.35 => ("clump_grass", 0.3 * patch, 0.6),
        v if v < 0.7 => ("perennial", 0.3 * patch, 0.55),
        _ => ("herb", 0.25 * patch, 0.3),
    })
}

fn merge(mut a: Lists, b: Lists) -> Lists {
    for (x, y) in a.iter_mut().zip(b) {
        if x.is_empty() { *x = y } else { x.extend(y) }
    }
    a
}
