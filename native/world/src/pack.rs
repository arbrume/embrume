//! The files of a world, as the game reads them (`docs/data.md`).
use std::fs;
use std::io;
use std::path::Path;

use arbrume_ecosystem::TreeInfo;
use bytemuck::{Pod, Zeroable};
use rayon::prelude::*;
use serde::{Deserialize, Serialize};

use crate::climate::{Biome, Climate, humidity, latitude, seasonality};
use crate::forest::{Forests, moisture};
use crate::grid::{DEPTH, Grid, WIDTH, cell_of, hash, to_x, to_z};
use crate::species::PLANTS;
use crate::ice;
use crate::sites::Site;
use crate::water::Water;

/// The file of `crate::crags`; a world without cliffs has none.
pub const CLIFFS: &str = "cliffs.bin";

/// Side of a tile of trees, in meters.
pub const TILE: f32 = 256.0;
/// Tiles from west to east, and in all: half as many from north to south.
pub const TILES: usize = 128;
pub const TILE_COUNT: usize = TILES * TILES / 2;
/// Columns of the maps other than the heights, and their cells.
pub const MAPS: usize = 4096;
pub const MAP_CELLS: usize = MAPS * MAPS / 2;
/// Wetness stored as 255, which marks the beds of the streams.
pub const STREAM_BED: f32 = 20.0;
/// Range of the temperatures stored in one byte, in degrees Celsius.
pub const TEMPERATURE: [f32; 2] = [-15.0, 30.0];

/// One tree of `trees.bin`.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Pod, Zeroable)]
#[repr(C)]
pub struct Tree {
    /// Place in its tile, in 1/65536 of its side.
    pub x: u16,
    pub z: u16,
    /// Height, in centimeters.
    pub height: u16,
    pub species: u8,
    pub seed: u8,
}

/// `world.json`.
#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct Meta {
    pub seed: u32,
    /// Way around the world and from north to south, in meters.
    pub width: f32,
    pub depth: f32,
    /// Columns of the maps; they have half as many rows.
    pub height_samples: usize,
    pub map_samples: usize,
    pub trees: usize,
    pub species: Vec<SpeciesMeta>,
    /// Polylines of `[x, level, z, width]`.
    pub streams: Vec<Vec<[f32; 4]>>,
    /// Special places, one on each main island.
    #[serde(default)]
    pub sites: Vec<Site>,
    /// Where the game begins; a world without cliffs has none.
    #[serde(default)]
    pub start: Option<[f32; 3]>,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct SpeciesMeta {
    pub key: String,
    pub name: String,
    pub latin: String,
    pub height: f32,
    pub dbh: f32,
    pub green: f32,
    pub dry: f32,
}

/// The trees sorted by tile: the index of the first tree of each tile, then the trees.
pub fn tiled(trees: &[TreeInfo]) -> (Vec<u32>, Vec<Tree>) {
    let mut keyed: Vec<(u32, Tree)> = trees
        .par_iter()
        .map(|t| {
            let (x, z) = (t.x as f32 / TILE, t.y as f32 / TILE);
            let (i, j) = ((x as usize).min(TILES - 1), (z as usize).min(TILES / 2 - 1));
            let part = |v: f32, k: usize| ((v - k as f32) * 65536.0).clamp(0.0, 65535.0) as u16;
            let tree = Tree {
                x: part(x, i),
                z: part(z, j),
                height: (t.h * 100.0).min(65535.0) as u16,
                species: t.s as u8,
                seed: hash(t.cx, t.cy, 77) as u8,
            };
            ((j * TILES + i) as u32, tree)
        })
        .collect();
    keyed.par_sort_unstable_by_key(|(tile, t)| (*tile, u16::MAX - t.height, t.x, t.z));
    let mut first = vec![0_u32; TILE_COUNT + 1];
    keyed.iter().for_each(|(tile, _)| first[*tile as usize + 1] += 1);
    for k in 0..TILE_COUNT {
        first[k + 1] += first[k];
    }
    (first, keyed.into_iter().map(|(_, t)| t).collect())
}

/// Largest value of the pack ice in the fourth byte of `canopy.bin`: more is the shelf.
pub const PACK: f32 = 200.0;

/// Height of the canopy in units of 0.25 m, its cover, and its most common species, 8 m
/// cells: what the far forests are drawn from. Then the ice: the share of the sea under floes,
/// or 255 on the shelf and the water at its foot.
fn canopy(trees: &[TreeInfo]) -> Vec<[u8; 4]> {
    let cell = WIDTH / MAPS as f32;
    let mut cover = vec![0.0_f32; MAP_CELLS];
    let mut top = vec![0.0_f32; MAP_CELLS];
    let mut most = vec![(0.0_f32, 0_u8); MAP_CELLS];
    for t in trees {
        let (i, j) = ((t.x as f32 / cell) as usize, (t.y as f32 / cell) as usize);
        let k = j.min(MAPS / 2 - 1) * MAPS + i.min(MAPS - 1);
        let radius = PLANTS[t.s].crown * t.h as f32;
        let area = std::f32::consts::PI * radius * radius / (cell * cell);
        cover[k] += area;
        top[k] = top[k].max(t.h as f32);
        if area > most[k].0 {
            most[k] = (area, t.s as u8 + 1);
        }
    }
    let byte = |v: f32| v.clamp(0.0, 255.0) as u8;
    (0..MAP_CELLS)
        .into_par_iter()
        .map(|k| {
            let (x, z) = (to_x(k % MAPS, cell), to_z(k / MAPS, cell));
            // The cliff under a sample just off the front is ice as well.
            let frozen = if z.abs() > 6000.0 && ice::inside(x, z) > -24.0 { 255.0 } else { ice::pack(x, z) * PACK };
            [byte(top[k] * 4.0), byte(255.0 * (1.0 - (-1.3 * cover[k]).exp())), most[k].1, byte(frozen)]
        })
        .collect()
}

/// Rise over run of the ground, over 16 m.
pub fn slope(h: &Grid, x: f32, z: f32) -> f32 {
    let run = |dx: f32, dz: f32| h.sample(x + dx, z + dz) - h.sample(x - dx, z - dz);
    run(8.0, 0.0).hypot(run(0.0, 8.0)) / 16.0
}

/// Biome of a place; flat land that gathers water is a marsh.
pub fn biome_at(climate: &Climate, x: f32, z: f32, y: f32, wetness: f32, slope: f32) -> Biome {
    if y <= 0.0 {
        return Biome::Sea;
    }
    if ice::on_shelf(x, z) {
        return Biome::Ice;
    }
    let t = climate.temperature_at(z, y);
    let zonal = Biome::of_climate(t, t + seasonality(latitude(z)), climate.rain.sample(x, z));
    match zonal {
        Biome::Snow | Biome::Tundra => zonal,
        _ if y < 2.2 => Biome::Beach,
        _ if wetness > 8.3 && slope < 0.07 && y < 90.0 => Biome::Wetland,
        _ => zonal,
    }
}

/// The parts of a world, ready to be written.
pub struct World<'a> {
    pub seed: u32,
    pub heights: &'a Grid,
    pub climate: &'a Climate,
    pub water: &'a Water,
    pub forests: &'a Forests,
    pub sites: &'a [Site],
    pub start: Option<[f32; 3]>,
}

impl World<'_> {
    /// The cells of the maps that a stream crosses.
    fn streams(&self) -> Vec<bool> {
        let mut out = vec![false; MAP_CELLS];
        for pair in self.water.streams.iter().flat_map(|s| s.points.windows(2)) {
            for s in 0..=8 {
                let at = |c: usize| pair[0][c] + (pair[1][c] - pair[0][c]) * s as f32 / 8.0;
                out[cell_of(at(0), at(2), MAPS)] = true;
            }
        }
        out
    }

    /// Temperature, moisture, light under the trees and wetness, one byte each.
    fn ground(&self) -> (Vec<[u8; 4]>, Vec<u8>) {
        let cell = WIDTH / MAPS as f32;
        let streams = self.streams();
        (0..MAP_CELLS)
            .into_par_iter()
            .map(|k| {
                let (x, z) = (to_x(k % MAPS, cell), to_z(k / MAPS, cell));
                let y = self.heights.sample(x, z);
                let t = self.climate.temperature_at(z, y);
                let rain = self.climate.rain.sample(x, z);
                let wetness = self.water.wetness.sample(x, z);
                let unit = |v: f32| (v.clamp(0.0, 1.0) * 255.0 + 0.5) as u8;
                debug_assert!(humidity(t, rain) >= 0.0);
                let ground = [
                    unit((t - TEMPERATURE[0]) / (TEMPERATURE[1] - TEMPERATURE[0])),
                    unit(moisture(t, rain, wetness)),
                    unit(self.forests.light[k]),
                    if streams[k] { 255 } else { unit(wetness / STREAM_BED) },
                ];
                (ground, biome_at(self.climate, x, z, y, wetness, slope(self.heights, x, z)) as u8)
            })
            .unzip()
    }

    /// Writes the world into the folder `out`.
    pub fn write(&self, out: &Path) -> io::Result<()> {
        fs::create_dir_all(out)?;
        let (ground, biome) = self.ground();
        let (first, trees) = tiled(&self.forests.trees);
        fs::write(out.join("heights.bin"), bytemuck::cast_slice(&self.heights.v))?;
        fs::write(out.join("ground.bin"), bytemuck::cast_slice(&ground))?;
        fs::write(out.join("biome.bin"), &biome)?;
        fs::write(out.join("canopy.bin"), bytemuck::cast_slice(&canopy(&self.forests.trees)))?;
        let mut bytes = bytemuck::cast_slice::<u32, u8>(&first).to_vec();
        bytes.extend_from_slice(bytemuck::cast_slice(&trees));
        fs::write(out.join("trees.bin"), bytes)?;
        let meta = Meta {
            seed: self.seed,
            width: WIDTH,
            depth: DEPTH,
            height_samples: self.heights.n,
            map_samples: MAPS,
            trees: trees.len(),
            species: PLANTS.iter().map(SpeciesMeta::from).collect(),
            streams: self.water.streams.iter().map(|s| s.points.clone()).collect(),
            sites: self.sites.to_vec(),
            start: self.start,
        };
        // Written last: a folder with a `world.json` is complete.
        fs::write(out.join("world.json"), serde_json::to_vec(&meta)?)
    }
}

impl From<&crate::species::Plant> for SpeciesMeta {
    fn from(p: &crate::species::Plant) -> Self {
        Self {
            key: p.key.to_owned(),
            name: p.name.to_owned(),
            latin: p.latin.to_owned(),
            height: p.height,
            dbh: p.dbh,
            green: p.green,
            dry: p.dry,
        }
    }
}

/// Reads `trees.bin`: the first tree of each tile, then the trees.
pub fn read_trees(path: &Path) -> io::Result<(Vec<u32>, Vec<Tree>)> {
    let bytes = fs::read(path)?;
    let head = 4 * (TILE_COUNT + 1);
    let bad = || io::Error::new(io::ErrorKind::InvalidData, format!("{}: not a tree file", path.display()));
    if bytes.len() < head || (bytes.len() - head) % size_of::<Tree>() != 0 {
        return Err(bad());
    }
    let first: Vec<u32> = bytemuck::pod_collect_to_vec(&bytes[..head]);
    let trees: Vec<Tree> = bytemuck::pod_collect_to_vec(&bytes[head..]);
    if first.last().copied() != Some(trees.len() as u32) || first.windows(2).any(|w| w[0] > w[1]) {
        return Err(bad());
    }
    Ok((first, trees))
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn trees_are_filed_by_tile() {
        let at = |x: f64, y: f64, h: f64| TreeInfo { s: 3, h, cx: x as i32 / 2, cy: y as i32 / 2, x, y, c: 1.0, age: 9.0, dbh: 0.1 };
        let (first, trees) = tiled(&[at(300.0, 10.0, 5.0), at(128.0, 64.0, 7.5), at(301.0, 12.0, 9.0)]);
        assert_eq!((first.len(), &first[..3]), (128 * 64 + 1, &[0, 1, 3][..]));
        assert_eq!((trees[0].x, trees[0].z, trees[0].height), (32768, 16384, 750));
        assert_eq!(trees[1].height, 900);
    }
}
