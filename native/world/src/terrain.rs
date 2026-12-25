//! Terrain: mountains raised by uplift and cut by rivers, then drowned by the sea.
//!
//! The relief comes from the stream power law `dh/dt = U - K A^m S`, solved with the
//! implicit scheme of Braun and Willett (2013) along the drainage tree of a priority flood
//! (Barnes et al. 2014), as Cordonnier et al. (2016) do for graphics. The land is eroded
//! down to a base level below the present sea and then flooded, which gives rias, straits
//! and skerries where valleys and foothills drown, as the end of the last ice age did.

use std::cmp::Reverse;
use std::collections::BinaryHeap;

use rayon::prelude::*;

use crate::grid::{Grid, fbm, noise, smoothstep};
use crate::islands::{ruggedness, uplift};

/// Exponent of the drainage area in the stream power law.
const AREA_EXPONENT: f32 = 0.45;

/// Drainage area added everywhere, in square meters: under it, creep and slides shape the
/// slope instead of a stream, which keeps hillsides from steepening up to their crest.
const HILLSLOPE: f32 = 5.0e4;

/// What the terrain is made from.
#[derive(Debug, Clone, Copy)]
pub struct TerrainOptions {
    pub seed: u32,
    /// Height of the highest summit above the sea, in meters.
    pub summit: f32,
    /// Share of the map above the sea.
    pub land: f32,
    /// Columns of the final height map.
    pub samples: usize,
}

impl Default for TerrainOptions {
    fn default() -> Self {
        Self { seed: 7, summit: 1250.0, land: 0.13, samples: 8192 }
    }
}

/// Drainage of a height grid: every cell in an order where its receiver comes first.
pub struct Drainage {
    pub order: Vec<u32>,
    pub receiver: Vec<u32>,
}

/// Steps to the neighbours of a cell and their lengths in cells.
const AROUND: [(i32, i32, f32); 8] = [
    (1, 0, 1.0),
    (-1, 0, 1.0),
    (0, 1, 1.0),
    (0, -1, 1.0),
    (1, 1, std::f32::consts::SQRT_2),
    (1, -1, std::f32::consts::SQRT_2),
    (-1, 1, std::f32::consts::SQRT_2),
    (-1, -1, std::f32::consts::SQRT_2),
];

fn neighbours(n: usize, k: usize) -> impl Iterator<Item = (usize, f32)> {
    let (i, j) = ((k % n) as i32, (k / n) as i32);
    let (wide, high) = (n as i32, n as i32 / 2);
    AROUND.iter().filter_map(move |&(di, dj, d)| {
        let (a, b) = ((i + di).rem_euclid(wide), j + dj);
        (b >= 0 && b < high).then(|| (b as usize * n + a as usize, d))
    })
}

/// A height as an integer that sorts like it.
fn key(h: f32) -> i32 {
    (h * 4096.0) as i32
}

/// Priority flood from the cells at or under `base`: pits drain over their lowest pass.
pub fn drainage(h: &Grid, base: f32) -> Drainage {
    let (n, cells) = (h.n, h.v.len());
    let mut receiver: Vec<u32> = (0..cells as u32).collect();
    let mut order = Vec::with_capacity(cells);
    let mut seen = vec![false; cells];
    let mut heap = BinaryHeap::new();
    for k in 0..cells {
        if h.v[k] <= base || k / n == 0 || k / n == h.rows() - 1 {
            seen[k] = true;
            order.push(k as u32);
        }
    }
    let open = order.len();
    for &k in &order[..open] {
        if neighbours(n, k as usize).any(|(q, _)| !seen[q]) {
            heap.push(Reverse((key(h.v[k as usize]), k)));
        }
    }
    let mut done = vec![false; cells];
    order[..open].iter().for_each(|k| done[*k as usize] = true);
    while let Some(Reverse((level, k))) = heap.pop() {
        let k = k as usize;
        if !done[k] {
            done[k] = true;
            order.push(k as u32);
            let steepest = neighbours(n, k)
                .filter(|(q, _)| done[*q] && h.v[*q] < h.v[k])
                .map(|(q, d)| ((h.v[k] - h.v[q]) / d, q))
                .max_by(|a, b| a.0.total_cmp(&b.0));
            if let Some((_, q)) = steepest {
                receiver[k] = q as u32;
            }
        }
        for (q, _) in neighbours(n, k) {
            if !seen[q] {
                seen[q] = true;
                receiver[q] = k as u32;
                heap.push(Reverse((key(h.v[q]).max(level), q as u32)));
            }
        }
    }
    Drainage { order, receiver }
}

/// Sum of `weight` over everything upstream of each cell, itself included.
pub fn accumulate(d: &Drainage, weight: impl Fn(usize) -> f32) -> Vec<f32> {
    let mut sum: Vec<f32> = (0..d.receiver.len()).map(weight).collect();
    for &k in d.order.iter().rev() {
        let r = d.receiver[k as usize];
        if r != k {
            sum[r as usize] += sum[k as usize];
        }
    }
    sum
}

/// Distance between the centers of a cell and its receiver, in cells.
fn step(n: usize, a: usize, b: usize) -> f32 {
    if a % n != b % n && a / n != b / n { std::f32::consts::SQRT_2 } else { 1.0 }
}

/// The rock at each cell.
struct Rock {
    /// Steepest slope it holds.
    talus: Grid,
    /// Factor on the erodibility.
    soft: Grid,
}

impl Rock {
    fn new(n: usize, seed: u32) -> Self {
        let hard = Grid::from_fn(n, |x, z| 0.6 * fbm(x, z, 1800.0, 3, seed ^ 21) * 2.0 + 0.4 * noise(x, z, 260.0, seed ^ 22));
        Self {
            talus: hard.map(|v| (0.85 + 0.6 * v).clamp(0.5, 1.6)),
            soft: hard.map(|v| (-1.3 * v).exp()),
        }
    }
}

struct Erosion {
    steps: usize,
    dt: f32,
    /// Uplift of the strongest block, in meters per unit of time.
    rate: f32,
    /// Erodibility `K`.
    k: f32,
}

/// Runs the stream power law on `h` in place; cells without uplift are the base level.
fn erode(h: &mut Grid, raise: &Grid, rock: &Rock, e: &Erosion) {
    let n = h.n;
    let cell = h.cell();
    for _ in 0..e.steps {
        let d = drainage(h, 0.0);
        let area = accumulate(&d, |_| cell * cell);
        for &k in &d.order {
            let (k, r) = (k as usize, d.receiver[k as usize] as usize);
            if r == k {
                if raise.v[k] > 0.0 && h.v[k] <= 0.0 {
                    h.v[k] = 0.01;
                }
                continue;
            }
            let run = step(n, k, r) * cell;
            let f = e.k * rock.soft.v[k] * e.dt * (area[k] + HILLSLOPE).powf(AREA_EXPONENT) / run;
            let grown = h.v[k] + e.dt * e.rate * raise.v[k].max(0.0);
            let cut = (grown + f * h.v[r]) / (1.0 + f);
            h.v[k] = cut.min(h.v[r].max(0.0) + run * rock.talus.v[k]);
        }
        *h = diffuse(h, 0.06);
    }
}

/// One step of hillslope creep.
fn diffuse(h: &Grid, amount: f32) -> Grid {
    let n = h.n;
    let v = (0..h.v.len())
        .into_par_iter()
        .map(|k| {
            let (sum, count) = neighbours(n, k).take(4).fold((0.0, 0.0), |(s, c), (q, _)| (s + h.v[q], c + 1.0));
            h.v[k] + amount * (sum - count * h.v[k])
        })
        .collect();
    Grid { n, v }
}

/// The height map, in meters above the sea.
pub fn terrain(options: &TerrainOptions) -> Grid {
    let seed = options.seed;
    let raise = uplift(2048, seed);
    let mut h = Grid::from_fn(2048, |x, z| if raise.sample(x, z) > 0.0 { 3.0 + 2.0 * noise(x, z, 90.0, seed ^ 23) } else { 0.0 });
    let mut plan = Erosion { steps: 140, dt: 1.0, rate: 14.0, k: 0.16 };
    erode(&mut h, &raise, &Rock::new(2048, seed), &plan);
    // The relief is proportional to the uplift: set it so that the summit has its height.
    let grow = options.summit * 1.08 / h.v.iter().copied().fold(1.0, f32::max);
    eprintln!("relief scaled by {grow:.2}");
    plan.rate *= grow;
    plan.steps = 16;
    let raise = uplift(4096, seed);
    let mut h = Grid::from_fn(4096, |x, z| {
        let fine = if raise.sample(x, z) > 0.0 { 1.5 * noise(x, z, 40.0, seed ^ 24) } else { 0.0 };
        h.sample_cubic(x, z).max(0.0) * grow + fine
    });
    erode(&mut h, &raise, &Rock::new(4096, seed), &plan);
    drown(&h, options)
}

/// Brings every slope under what its rock holds: most hillsides stand at the angle of
/// repose of their debris, and hard rock keeps cliffs.
fn settle(h: &mut Grid, seed: u32) {
    let (n, cell, cells) = (h.n, h.cell(), h.v.len());
    let limit = Grid::from_fn(n, |x, z| {
        let hard = fbm(x, z, 700.0, 3, seed ^ 51) + 0.6 * fbm(x, z, 150.0, 3, seed ^ 52);
        (0.64 + 0.9 * smoothstep(0.05, 0.75, hard) + 0.25 * hard.min(0.0)) * ruggedness(x, z)
    });
    let mut lower = |k: usize| {
        for (q, d) in neighbours(n, k) {
            h.v[k] = h.v[k].min(h.v[q] + limit.v[k] * d * cell);
        }
    };
    for _ in 0..3 {
        (0..cells).for_each(&mut lower);
        (0..cells).rev().for_each(&mut lower);
    }
}

/// Floods the eroded land to the wanted share of land, scales the summit, and shapes the
/// sea floor and the detail finer than the erosion grid.
fn drown(h: &Grid, options: &TerrainOptions) -> Grid {
    let mut sorted = h.v.clone();
    sorted.par_sort_unstable_by(f32::total_cmp);
    let sea = sorted[((1.0 - options.land) * (sorted.len() - 1) as f32) as usize];
    let top = sorted[sorted.len() - 1];
    let scale = options.summit / (top - sea);
    // `settle` lowers the summits: the high ground starts higher to keep their height.
    let lift = |v: f32| v * (1.0 + smoothstep(30.0, 400.0, v));
    let seed = options.seed;
    let mut coarse = Grid { n: h.n, v: h.v.par_iter().map(|v| lift((v - sea) * scale)).collect() };
    settle(&mut coarse, seed);
    let sea_depth = sea * scale;
    // How far from land the floor lies, as a blurred land mask.
    let near = coarse.reduced(8).map(|v| f32::from(v > -0.6 * sea_depth)).blurred(60);
    Grid::from_fn(options.samples, |x, z| {
        let base = coarse.sample_cubic(x, z);
        let g = 24.0;
        let slope = ((coarse.sample(x + g, z) - coarse.sample(x - g, z)).powi(2)
            + (coarse.sample(x, z + g) - coarse.sample(x, z - g)).powi(2))
        .sqrt()
            / (2.0 * g);
        let rough = smoothstep(0.15, 1.0, slope);
        let detail = (1.0 + 7.0 * rough) * fbm(x, z, 60.0, 4, seed ^ 31);
        let deep = (1.0 - near.sample(x, z)) * 160.0 * (1.0 + 0.4 * fbm(x, z, 1500.0, 4, seed ^ 32));
        let below = smoothstep(0.0, -sea_depth.max(1.0), base);
        base + detail * smoothstep(-6.0, 6.0, base).max(0.25) - deep * below
    })
}
