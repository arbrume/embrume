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

use crate::grid::{Grid, SIZE, draw, fbm, noise, smoothstep};

/// Exponent of the drainage area in the stream power law.
const AREA_EXPONENT: f32 = 0.45;

/// Drainage area added everywhere, in square meters: under it, creep and slides shape the
/// slope instead of a stream, which keeps hillsides from steepening up to their crest.
const HILLSLOPE: f32 = 5.0e4;

/// Uplift of the shelf around the mountains, relative to the main range.
const LOWLAND: f32 = 0.055;

/// What the terrain is made from.
#[derive(Debug, Clone, Copy)]
pub struct TerrainOptions {
    pub seed: u32,
    /// Height of the highest summit above the sea, in meters.
    pub summit: f32,
    /// Share of the map above the sea.
    pub land: f32,
    /// Samples per side of the final height map.
    pub samples: usize,
}

impl Default for TerrainOptions {
    fn default() -> Self {
        Self { seed: 7, summit: 960.0, land: 0.20, samples: 4096 }
    }
}

/// One raised block of crust.
struct Massif {
    at: [f32; 2],
    /// Half length along and across its axis, in meters.
    half: [f32; 2],
    axis: f32,
    uplift: f32,
}

/// The blocks of an archipelago: one large island off the centre, a few middle ones on a
/// jittered ring, two at each end of the map, and many small ones.
fn massifs(seed: u32) -> Vec<Massif> {
    let r = |k: i32, d: i32| draw(k, d, seed ^ 0x51AB);
    let mut out = Vec::new();
    let turn = r(0, 0) * std::f32::consts::TAU;
    out.push(Massif {
        at: [1500.0 * turn.cos(), 1500.0 * turn.sin()],
        half: [2300.0, 1250.0],
        axis: r(0, 1) * std::f32::consts::PI,
        uplift: 1.0,
    });
    for k in 1..=7 {
        let angle = turn + (k as f32 + 0.6 * (r(k, 0) - 0.5)) * std::f32::consts::TAU / 7.0;
        let far = 5000.0 + 1300.0 * r(k, 1);
        let size = 650.0 + 600.0 * r(k, 2);
        out.push(Massif {
            at: [far * angle.cos(), far * angle.sin()],
            half: [size * (1.2 + 0.7 * r(k, 3)), size * 0.8],
            axis: r(k, 4) * std::f32::consts::PI,
            uplift: 0.35 + 0.5 * r(k, 5),
        });
    }
    // The coldest and the warmest shores need land too.
    for k in 80..84 {
        let north = if k < 82 { -1.0 } else { 1.0 };
        let east = if k % 2 == 0 { -1.0 } else { 1.0 };
        let size = 650.0 + 350.0 * r(k, 2);
        out.push(Massif {
            at: [east * (1800.0 + 3000.0 * r(k, 0)), north * (5500.0 + 500.0 * r(k, 1))],
            half: [size * (1.2 + 0.5 * r(k, 3)), size * 0.85],
            axis: r(k, 4) * std::f32::consts::PI,
            uplift: 0.25 + 0.3 * r(k, 5),
        });
    }
    for k in 8..80 {
        let size = 180.0 + 520.0 * r(k, 2) * r(k, 3);
        let place = |d: i32| (r(k, d) - 0.5) * (SIZE - 2400.0);
        out.push(Massif {
            at: [place(0), place(1)],
            half: [size * (1.0 + r(k, 4)), size],
            axis: r(k, 5) * std::f32::consts::PI,
            uplift: 0.15 + 0.35 * r(k, 6),
        });
    }
    out
}

/// Relative uplift, 1 under the main range, 0 at sea.
fn uplift(n: usize, seed: u32) -> Grid {
    let blocks = massifs(seed);
    Grid::from_fn(n, |x, z| {
        let warp = |s: u32| 900.0 * fbm(x / 3000.0, z / 3000.0, 4, seed ^ s);
        let (px, pz) = (x + warp(11), z + warp(12));
        let mut sum = 0.0_f32;
        for b in &blocks {
            let (dx, dz) = (px - b.at[0], pz - b.at[1]);
            let (s, c) = b.axis.sin_cos();
            let u = (dx * c + dz * s) / b.half[0];
            let v = (dz * c - dx * s) / b.half[1];
            let d = (u * u + v * v).sqrt();
            // A mountain core on a wide low shelf, whose hills become the coastal lowlands.
            let core = b.uplift * (1.0 - smoothstep(0.05, 1.0, d)).powf(2.0);
            let body = core + LOWLAND * (1.0 - smoothstep(0.9, 1.9, d));
            sum = sum.max(body) + 0.2 * sum.min(body);
        }
        // The border is rounded and bent, so that no coast follows the edge of the map.
        let out = (x.abs().powi(6) + z.abs().powi(6)).powf(1.0 / 6.0) + 0.9 * warp(14);
        let edge = 1.0 - smoothstep(0.76, 0.93, out / (SIZE * 0.5));
        let rough = 1.0 + 0.9 * fbm(x / 1300.0, z / 1300.0, 4, seed ^ 13);
        (sum * rough - 0.016) * edge
    })
}

/// Drainage of a height grid: every cell in an order where its receiver comes first.
pub struct Drainage {
    pub order: Vec<u32>,
    pub receiver: Vec<u32>,
}

/// Neighbours of a cell and their distances in cells.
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
    let side = n as i32;
    AROUND.iter().filter_map(move |&(di, dj, d)| {
        let (a, b) = (i + di, j + dj);
        (a >= 0 && b >= 0 && a < side && b < side).then(|| (b as usize * n + a as usize, d))
    })
}

/// A height as an integer that sorts like it.
fn key(h: f32) -> i32 {
    (h * 4096.0) as i32
}

/// Priority flood from the cells at or under `base`: pits drain over their lowest pass.
pub fn drainage(h: &Grid, base: f32) -> Drainage {
    let n = h.n;
    let mut receiver: Vec<u32> = (0..(n * n) as u32).collect();
    let mut order = Vec::with_capacity(n * n);
    let mut seen = vec![false; n * n];
    let mut heap = BinaryHeap::new();
    for k in 0..n * n {
        if h.v[k] <= base || k % n == 0 || k % n == n - 1 || k / n == 0 || k / n == n - 1 {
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
    let mut done = vec![false; n * n];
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
        let hard = Grid::from_fn(n, |x, z| 0.6 * fbm(x / 1800.0, z / 1800.0, 3, seed ^ 21) * 2.0 + 0.4 * noise(x / 260.0, z / 260.0, seed ^ 22));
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
    let v = (0..n * n)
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
    let raise = uplift(1024, seed);
    let mut h = Grid::from_fn(1024, |x, z| if raise.sample(x, z) > 0.0 { 3.0 + 2.0 * noise(x / 90.0, z / 90.0, seed ^ 23) } else { 0.0 });
    let mut plan = Erosion { steps: 140, dt: 1.0, rate: 14.0, k: 0.16 };
    erode(&mut h, &raise, &Rock::new(1024, seed), &plan);
    // The relief is proportional to the uplift: set it so that the summit has its height.
    let grow = options.summit * 1.08 / h.v.iter().copied().fold(1.0, f32::max);
    eprintln!("relief scaled by {grow:.2}");
    plan.rate *= grow;
    plan.steps = 16;
    let raise = uplift(2048, seed);
    let mut h = Grid::from_fn(2048, |x, z| {
        let fine = if raise.sample(x, z) > 0.0 { 1.5 * noise(x / 40.0, z / 40.0, seed ^ 24) } else { 0.0 };
        h.sample_cubic(x, z).max(0.0) * grow + fine
    });
    erode(&mut h, &raise, &Rock::new(2048, seed), &plan);
    drown(&h, options)
}

/// Brings every slope under what its rock holds: most hillsides stand at the angle of
/// repose of their debris, and hard rock keeps cliffs.
fn settle(h: &mut Grid, seed: u32) {
    let (n, cell) = (h.n, h.cell());
    let limit = Grid::from_fn(n, |x, z| {
        let hard = fbm(x / 700.0, z / 700.0, 3, seed ^ 51) + 0.6 * fbm(x / 150.0, z / 150.0, 3, seed ^ 52);
        0.64 + 0.9 * smoothstep(0.05, 0.75, hard) + 0.25 * hard.min(0.0)
    });
    let mut lower = |k: usize| {
        for (q, d) in neighbours(n, k) {
            h.v[k] = h.v[k].min(h.v[q] + limit.v[k] * d * cell);
        }
    };
    for _ in 0..3 {
        (0..n * n).for_each(&mut lower);
        (0..n * n).rev().for_each(&mut lower);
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
        let detail = (1.0 + 7.0 * rough) * fbm(x / 60.0, z / 60.0, 4, seed ^ 31);
        let deep = (1.0 - near.sample(x, z)) * 160.0 * (1.0 + 0.4 * fbm(x / 1500.0, z / 1500.0, 4, seed ^ 32));
        let below = smoothstep(0.0, -sea_depth.max(1.0), base);
        base + detail * smoothstep(-6.0, 6.0, base).max(0.25) - deep * below
    })
}
