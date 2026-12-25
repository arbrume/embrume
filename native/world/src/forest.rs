//! The forests: Arbrume's ecosystem simulation over the archipelago, window by window.

use std::collections::HashMap;

use arbrume_ecosystem::gpu::{GpuBackend, GpuOptions};
use arbrume_ecosystem::resource_map::ScalarField2;
use arbrume_ecosystem::saplings::{Sapling, SaplingSettings, instantiate_saplings};
use arbrume_ecosystem::{
    Buffers, CpuBackend, EcosystemData, EcosystemError, EcosystemSimulation, ResourceData, Site, TemperatureMap, TreeInfo,
};
use arbrume_forest::Terrain;
use rayon::prelude::*;

use crate::climate::{Climate, humidity, latitude, sea_temperature, seasonality};
use crate::grid::{DEPTH, Grid, WIDTH, cell_of, draw, fbm, smoothstep};
use crate::species::{PLANTS, Plant, ecosystem};
use crate::water::Water;

/// Side of a window, in meters: a simulation of 2 048 x 2 048 cells.
const WINDOW: f32 = 4096.0;
/// Bands of a window between the latitudes whose sun is computed.
const BANDS: usize = 4;
/// Side of a cell of the simulation.
const CELL: f32 = 2.0;
/// Degrees between the two climates the simulation interpolates.
const RANGE: f32 = 40.0;
/// Height at which a plant takes a cell of its own, low enough for the shrubs.
pub const LIMIT: f32 = 2.5;

/// The plants of the world, with cells and positions counted from its north-west corner, on the seam.
#[derive(Debug, Default)]
pub struct Forests {
    pub trees: Vec<TreeInfo>,
    pub saplings: Vec<Sapling>,
    /// Share of the light that reaches the ground, 8 m cells.
    pub light: Vec<f32>,
}

/// Columns of [`Forests::light`].
pub const LIGHT_SAMPLES: usize = 4096;

/// The moisture index of the simulation: how much of the rain the climate leaves, and how
/// much of it the relief brings to a place.
pub fn moisture(temperature: f32, rain: f32, wetness: f32) -> f32 {
    let climate = 1.0 - (-0.85 * humidity(temperature, rain)).exp();
    (climate + 0.055 * (wetness - 6.5)).clamp(0.02, 1.0)
}

struct Window<'a> {
    origin: [f32; 2],
    heights: &'a Grid,
    climate: &'a Climate,
    water: &'a Water,
    /// Cells on or beside a stream.
    channel: &'a Grid,
}

impl Window<'_> {
    fn field(&self, f: impl Fn(f32, f32) -> f32 + Sync) -> ScalarField2 {
        let n = (WINDOW / CELL) as usize;
        let at = |k: usize, o: f32| o + (k as f32 + 0.5) * CELL;
        let field = (0..n * n)
            .into_par_iter()
            .map(|k| f(at(k % n, self.origin[0]), at(k / n, self.origin[1])))
            .collect();
        ScalarField2 { nx: n, ny: n, field }
    }

    /// Sets the boosts of the species of special habitats.
    fn favour(&self, buffers: &mut Buffers, which: &[usize]) -> Result<(), EcosystemError> {
        let (nx, ny) = (buffers.dims.nx10 as usize, buffers.dims.ny10 as usize);
        for (s, plant) in which.iter().map(|s| &PLANTS[*s]).enumerate() {
            let field = (0..nx * ny)
                .into_par_iter()
                .map(|k| {
                    let at = |c: usize, o: f32| o + (c as f32 + 0.5) * 10.0;
                    let (x, z) = (at(k % nx, self.origin[0]), at(k / nx, self.origin[1]));
                    let y = self.heights.sample(x, z);
                    habitat(plant.key, self.water.wetness.sample(x, z), self.climate.temperature_at(z, y))
                })
                .collect();
            buffers.set_boost(s, &ScalarField2 { nx, ny, field })?;
        }
        Ok(())
    }

    /// The maps of a terrain with the sun of its latitude. A place takes it from the two
    /// closest of some latitudes, so that neighbouring windows agree on their common edge.
    fn sun(&self, terrain: &Terrain) -> Result<ResourceData, EcosystemError> {
        // The south is the north seen in a mirror: its slopes to the pole are turned to face
        // north, and its summer falls in the same months.
        let south = self.origin[1] >= 0.0;
        let [columns, rows] = terrain.samples();
        let turned: Vec<f32> = terrain.heights().chunks(columns).rev().flatten().copied().collect();
        let mirror = Terrain::from_grid(self.origin, terrain.size(), columns, rows, turned).map_err(|e| EcosystemError::Environment(e.to_string()))?;
        let at = |k: usize| latitude(self.origin[1] + WINDOW * k as f32 / BANDS as f32).abs();
        let of = |k: usize| {
            let site = Site { latitude: f64::from(at(k)), ..Site::default() };
            ResourceData::from_terrain(if south { &mirror } else { terrain }, &site)
        };
        let all: Vec<ResourceData> = (0..=BANDS).into_par_iter().map(of).collect::<Result<_, _>>()?;
        let mut maps = ResourceData::from_terrain(terrain, &Site::default())?;
        for (month, map) in maps.sun_map.iter_mut().enumerate() {
            let (n, high) = (map.nx, map.ny);
            map.field.par_chunks_mut(n).enumerate().for_each(|(j, out)| {
                let share = (j as f32 + 0.5) / high as f32;
                let band = ((share * BANDS as f32) as usize).min(BANDS - 1);
                let here = latitude(self.origin[1] + WINDOW * share).abs();
                let t = ((here - at(band)) / (at(band + 1) - at(band))).clamp(0.0, 1.0);
                let row = if south { high - 1 - j } else { j };
                let read = |k: usize| &all[k].sun_map[month].field[row * n..(row + 1) * n];
                for ((o, p), q) in out.iter_mut().zip(read(band)).zip(read(band + 1)) {
                    *o = p + (q - p) * t;
                }
            });
        }
        Ok(maps)
    }

    /// The abiotic maps, and the species that some of the land can bear.
    fn resources(&self) -> Result<(ResourceData, Vec<usize>), EcosystemError> {
        let samples = (WINDOW / 8.0) as usize + 1;
        let heights = (0..samples * samples)
            .map(|k| self.heights.sample(self.origin[0] + (k % samples) as f32 * 8.0, self.origin[1] + (k / samples) as f32 * 8.0))
            .collect();
        let terrain = Terrain::from_grid(self.origin, [WINDOW, WINDOW], samples, samples, heights)
            .map_err(|e| EcosystemError::Environment(e.to_string()))?;
        let mut maps = self.sun(&terrain)?;
        let warmth = |x: f32, z: f32| self.climate.temperature_at(z, self.heights.sample(x, z));
        maps.moist_map = self.field(|x, z| {
            moisture(warmth(x, z), self.climate.rain.sample(x, z), self.water.wetness.sample(x, z))
        });
        // The simulation takes one map between two monthly curves: that of the coldest and
        // that of the warmest place of the world.
        let warm = sea_temperature(0.0);
        let cold = warm - RANGE;
        maps.temp_map = TemperatureMap {
            map: self.field(|x, z| (warmth(x, z) - cold) / RANGE),
            min_temps: months(cold, season(cold)),
            max_temps: months(warm, season(warm)),
        };
        maps.mask_map = self.field(|x, z| {
            let y = self.heights.sample(x, z);
            let g = 3.0;
            let dx = self.heights.sample(x + g, z) - self.heights.sample(x - g, z);
            let dz = self.heights.sample(x, z + g) - self.heights.sample(x, z - g);
            let steep = dx.hypot(dz) / (2.0 * g) > 1.15;
            f32::from(y < 1.6 || steep || self.channel.sample(x, z) > 0.3)
        });
        let kept = species(&maps);
        Ok((maps, kept))
    }
}

/// Where a species of a special habitat is helped, as a boost of its vigor.
fn habitat(key: &str, wetness: f32, temperature: f32) -> f32 {
    let bank = smoothstep(8.5, 11.0, wetness);
    match key {
        // `strand` and `banks` plant these.
        "white_willow" | "black_poplar" | "coconut" => -1.0,
        "umbrella_acacia" => 0.5 * smoothstep(20.5, 23.0, temperature),
        "bamboo" => 0.45 * bank,
        "cecropia" | "larch" | "juniper" => 0.3,
        _ => 0.0,
    }
}

/// Species whose temperature and moisture ranges meet some of the land.
fn species(maps: &ResourceData) -> Vec<usize> {
    let cold = sea_temperature(0.0) - RANGE;
    let land: Vec<(f32, f32)> = (0..maps.mask_map.field.len())
        .step_by(97)
        .filter(|k| maps.mask_map.field[*k] == 0.0)
        .map(|k| (maps.temp_map.map.field[k] * RANGE + cold, maps.moist_map.field[k]))
        .collect();
    let fits = |p: &Plant, (t, m): (f32, f32)| {
        (t + 0.55 * season(t) - p.warmth[0]).abs() < 0.95 * p.warmth[1] && (m - p.moisture[0]).abs() < p.moisture[1]
    };
    (0..PLANTS.len())
        .filter(|s| land.iter().filter(|c| fits(&PLANTS[*s], **c)).count() * 1000 > land.len())
        .collect()
}

/// Half the yearly range of temperature where the mean is `mean`: the simulation takes one
/// line between two climates, close to [`crate::climate::seasonality`] on the shores.
fn season(mean: f32) -> f32 {
    (1.2 + 0.24 * (27.0 - mean)).clamp(0.6, 11.0)
}

/// Whether a plant is drawn: the open woods of dry land are sparser than the simulation
/// leaves them, the understorey counts more plants than a view can show, and trees give way
/// to the tundra where the `warmest` month falls under 10 degrees (Köppen).
fn kept(t: &TreeInfo, moisture: f32, warmest: f32) -> bool {
    let dry = 0.12 + 0.88 * smoothstep(0.10, 0.34, moisture);
    let tall = 0.35 + 0.65 * smoothstep(5.0, 11.0, t.h as f32);
    draw(t.cx, t.cy, 0x7ee5) < dry * tall * smoothstep(8.2, 11.0, warmest)
}

/// Monthly temperatures of a mean and a half range.
fn months(mean: f32, range: f32) -> [f64; 12] {
    std::array::from_fn(|m| {
        let phase = (m as f32 - 6.3) / 12.0 * std::f32::consts::TAU;
        f64::from(mean + range * phase.cos())
    })
}

/// Runs the simulation and returns its last state.
fn run(buffers: Buffers, years: usize) -> Result<Buffers, EcosystemError> {
    match GpuBackend::new(buffers.clone(), &GpuOptions::default()) {
        Ok(backend) => {
            let mut sim = EcosystemSimulation::new(backend);
            sim.settings.limit = LIMIT;
            sim.simulate_year(years)?;
            Ok(arbrume_ecosystem::Backend::state(&mut sim.backend)?.clone())
        }
        Err(_) => {
            let mut sim = EcosystemSimulation::new(CpuBackend::new(buffers));
            sim.settings.limit = LIMIT;
            sim.simulate_year(years)?;
            Ok(arbrume_ecosystem::Backend::state(&mut sim.backend)?.clone())
        }
    }
}

/// Grows `years` of forest on the islands. `report` is told each finished window.
pub fn grow(
    heights: &Grid,
    climate: &Climate,
    water: &Water,
    years: usize,
    report: &mut dyn FnMut(usize, usize),
) -> Result<Forests, EcosystemError> {
    let channel = channels(water);
    let (columns, rows) = ((WIDTH / WINDOW) as usize, (DEPTH / WINDOW) as usize);
    let warmest = |x: f32, z: f32| climate.temperature_at(z, heights.sample(x, z)) + seasonality(latitude(z));
    let mut out = Forests { light: vec![1.0; LIGHT_SAMPLES * LIGHT_SAMPLES / 2], ..Forests::default() };
    for w in 0..columns * rows {
        let cell = [(w % columns) as f32, (w / columns) as f32];
        let window = Window {
            origin: [cell[0] * WINDOW - WIDTH * 0.5, cell[1] * WINDOW - DEPTH * 0.5],
            heights,
            climate,
            water,
            channel: &channel,
        };
        let (maps, which) = window.resources()?;
        report(w, columns * rows);
        if which.is_empty() {
            continue;
        }
        let data = ecosystem(&which)?;
        let mut buffers = Buffers::new(&maps, &data)?;
        window.favour(&mut buffers, &which)?;
        let state = run(buffers, years)?;
        let shift = cell.map(|c| (c * WINDOW / CELL) as i32);
        collect(&mut out, &state, (&data, &which), shift, &maps.moist_map, &warmest);
    }
    out.trees.extend(strand(heights, climate));
    out.trees.extend(banks(heights, climate, water));
    out.trees = spaced(out.trees);
    Ok(out)
}

/// Share of the sum of their crown radii that two tall trees keep between their trunks.
const APART: f64 = 0.38;
/// Widest crown radius that [`spaced`] looks for, in meters.
const REACH: f64 = 12.0;

/// Drops the trees that stand under the crown of one about as tall: the simulation lets
/// two old trees grow in neighbouring cells of 2 m. The understorey stays.
fn spaced(mut trees: Vec<TreeInfo>) -> Vec<TreeInfo> {
    let radius = |t: &TreeInfo| (f64::from(PLANTS[t.s].crown) * t.h).min(REACH);
    let bin = |t: &TreeInfo| ((t.x / REACH) as i32, (t.y / REACH) as i32);
    trees.sort_by(|a, b| b.h.total_cmp(&a.h).then(a.x.total_cmp(&b.x)).then(a.y.total_cmp(&b.y)));
    let mut tall: HashMap<(i32, i32), Vec<TreeInfo>> = HashMap::new();
    trees.retain(|t| {
        if t.h < 6.0 {
            return true;
        }
        let (i, j) = bin(t);
        let near = (-1..=1).flat_map(|b| (-1..=1).map(move |a| (i + a, j + b)));
        let crowded = near.filter_map(|k| tall.get(&k)).flatten().any(|o| {
            o.h < 1.8 * t.h && (o.x - t.x).hypot(o.y - t.y) < APART * (radius(o) + radius(t))
        });
        if !crowded {
            tall.entry((i, j)).or_default().push(*t);
        }
        !crowded
    });
    trees
}

fn index(key: &str) -> Option<usize> {
    PLANTS.iter().position(|p| p.key == key)
}

/// A tree of a habitat too narrow for the cells of the simulation: `luck` in `[0, 1]`
/// sets its size.
fn planted(s: usize, x: f32, z: f32, luck: f32) -> TreeInfo {
    let plant = &PLANTS[s];
    let h = plant.height * (0.3 + 0.6 * luck.powf(0.7));
    let (x, y) = (x + WIDTH * 0.5, z + DEPTH * 0.5);
    TreeInfo {
        s,
        h: f64::from(h),
        cx: (x / CELL) as i32,
        cy: (y / CELL) as i32,
        x: f64::from(x),
        y: f64::from(y),
        c: 1.0,
        age: f64::from(plant.age * luck),
        dbh: f64::from(plant.diameter(h)),
    }
}

/// Coconut palms, whose nuts the sea brings, on the strands of the warm shores.
fn strand(heights: &Grid, climate: &Climate) -> Vec<TreeInfo> {
    const STEP: f32 = 6.0;
    let Some(palm) = index("coconut") else { return Vec::new() };
    let (n, rows) = ((WIDTH / STEP) as i32, (DEPTH / STEP) as i32);
    (0..n * rows)
        .into_par_iter()
        .filter_map(|k| {
            let (i, j) = (k % n, k / n);
            let at = |c: i32, d: u32| (c as f32 + draw(i, j, d)) * STEP;
            let (x, z) = (at(i, 61) - WIDTH * 0.5, at(j, 62) - DEPTH * 0.5);
            let y = heights.sample(x, z);
            let place = (1.4..7.0).contains(&y) && climate.temperature_at(z, y) > 23.0;
            let share = 0.55 * smoothstep(-0.15, 0.35, fbm(x, z, 90.0, 2, 63));
            (place && draw(i, j, 64) < share).then(|| planted(palm, x, z, draw(i, j, 65)))
        })
        .collect()
}

/// Willows and poplars on the banks of the temperate streams.
fn banks(heights: &Grid, climate: &Climate, water: &Water) -> Vec<TreeInfo> {
    let (Some(willow), Some(poplar)) = (index("white_willow"), index("black_poplar")) else { return Vec::new() };
    let mut out = Vec::new();
    for (r, pair) in water.streams.iter().flat_map(|s| s.points.windows(2)).enumerate() {
        let (a, b) = (pair[0], pair[1]);
        let (dx, dz) = (b[0] - a[0], b[2] - a[2]);
        let length = dx.hypot(dz).max(0.01);
        for side in 0..2 {
            let dice = |c: u32| draw(r as i32, side, 70 + c);
            if dice(0) > 0.55 {
                continue;
            }
            let off = (a[3] * 0.5 + 1.5 + 7.0 * dice(1)) * if side == 0 { 1.0 } else { -1.0 };
            let (x, z) = (a[0] + dx * dice(2) - dz / length * off, a[2] + dz * dice(2) + dx / length * off);
            let y = heights.sample(x, z);
            if y > 1.2 && (8.0..20.0).contains(&climate.temperature_at(z, y)) {
                out.push(planted(if dice(3) < 0.6 { willow } else { poplar }, x, z, dice(4)));
            }
        }
    }
    out
}

/// Adds the plants of a window to those of the world.
fn collect(out: &mut Forests, state: &Buffers, (data, which): (&EcosystemData, &[usize]), shift: [i32; 2], moisture: &ScalarField2, warmest: &dyn Fn(f32, f32) -> f32) {
    let trees = arbrume_ecosystem::ecosystem_simulation::compute_tree_instances(state, data);
    let wet = |t: &TreeInfo| moisture.field[t.cy as usize * moisture.nx + t.cx as usize];
    let warmth = |t: &TreeInfo| {
        let at = |v: f64, k: usize| v as f32 + shift[k] as f32 * CELL;
        warmest(at(t.x, 0) - WIDTH * 0.5, at(t.y, 1) - DEPTH * 0.5)
    };
    out.trees.extend(trees.into_iter().filter(|t| kept(t, wet(t), warmth(t))).map(|mut t| {
        t.s = which[t.s];
        t.x += f64::from(shift[0]) * f64::from(CELL);
        t.y += f64::from(shift[1]) * f64::from(CELL);
        t.cx += shift[0];
        t.cy += shift[1];
        t.dbh = f64::from(PLANTS[t.s].diameter(t.h as f32));
        t
    }));
    let settings = SaplingSettings { min_height: 1.0, height_bands: 1, ..SaplingSettings::default() };
    let young = instantiate_saplings(state, data, f64::from(LIMIT), &settings);
    out.saplings.extend(young.into_iter().map(|mut p| {
        p.species = which[usize::from(p.species)] as u16;
        p.position[0] += shift[0] as f32 * CELL;
        p.position[1] += shift[1] as f32 * CELL;
        p
    }));
    let n = state.dims.nx2 as usize;
    let k = (WIDTH / LIGHT_SAMPLES as f32 / CELL) as usize;
    for j in 0..n / k {
        for i in 0..n / k {
            let sum: f32 = (0..k * k).map(|d| state.lif[(j * k + d / k) * n + i * k + d % k]).sum();
            let (x, z) = (shift[0] as usize / k + i, shift[1] as usize / k + j);
            out.light[z * LIGHT_SAMPLES + x] = sum / (k * k) as f32;
        }
    }
}

/// 1 on the cells of 4 m that a stream covers.
fn channels(water: &Water) -> Grid {
    let mut out = Grid::new(8192, 0.0);
    for pair in water.streams.iter().flat_map(|s| s.points.windows(2)) {
        let (a, b) = (pair[0], pair[1]);
        for s in 0..8 {
            let t = s as f32 / 8.0;
            let at = |c: usize| a[c] + (b[c] - a[c]) * t;
            let k = cell_of(at(0), at(2), out.n);
            out.v[k] = 1.0;
        }
    }
    out
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn old_trees_keep_their_distance_and_the_understorey_stays() {
        let oak = index("oak").expect("the oak is a species of the game");
        let at = |x: f32, h: f64| TreeInfo { h, ..planted(oak, x, 0.0, 0.5) };
        let kept = spaced(vec![at(0.0, 24.0), at(3.0, 26.0), at(20.0, 25.0), at(3.5, 9.0), at(4.0, 3.0)]);
        let mut left: Vec<f64> = kept.iter().map(|t| t.h).collect();
        left.sort_by(f64::total_cmp);
        assert_eq!(left, [3.0, 9.0, 25.0, 26.0]);
    }
}
