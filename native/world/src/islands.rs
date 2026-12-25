//! Where the islands are: the uplift of the crust that the rivers then carve.
//!
//! Each belt of climate has a main island with smaller ones about it, and the ocean stays
//! open along the seam, so that no coast shows from the other side of it.
use std::f32::consts::{PI, TAU};

use crate::grid::{Grid, draw, fbm, gap, smoothstep};

/// No land lies farther east or west than this, in meters: the ocean along the seam is wider
/// than one can see across.
pub const SHORES: f32 = 12_900.0;
/// The same towards the poles, where the ice begins.
const POLEWARD: f32 = 7700.0;
/// Uplift of the shelf around the mountains, relative to the main range.
const LOWLAND: f32 = 0.055;

/// One raised block of crust.
#[derive(Debug, Clone, Copy)]
struct Massif {
    at: [f32; 2],
    /// Half length along and across its axis, in meters.
    half: [f32; 2],
    axis: f32,
    uplift: f32,
}

/// A main island: where its uplift is, and what marks its special place (`sites.rs`).
#[derive(Debug, Clone, Copy)]
pub struct Main {
    pub id: &'static str,
    pub climate: &'static str,
    pub form: &'static str,
    pub at: [f32; 2],
    /// Half length and width, in meters.
    pub half: [f32; 2],
    uplift: f32,
    /// How much steeper than elsewhere its slopes may stand.
    steep: f32,
}

const fn main(names: [&'static str; 3], at: [f32; 2], half: [f32; 2], [uplift, steep]: [f32; 2]) -> Main {
    Main { id: names[0], climate: names[1], form: names[2], at, half, uplift, steep }
}

/// The main islands lie along their belt of climate, which is narrow from north to south. Small
/// ones lie close by. The highest are in the cold, where their summits keep their snow.
pub const MAINS: [Main; 6] = [
    main(["first", "temperate", "cave"], [-1200.0, -4150.0], [1900.0, 860.0], [0.24, 1.0]),
    main(["boreal", "boreal", "stump"], [6200.0, -5900.0], [2000.0, 850.0], [1.45, 1.6]),
    main(["dry", "savanna", "needle"], [-8200.0, -2300.0], [1900.0, 700.0], [0.50, 1.0]),
    main(["tropics", "tropical", "crater"], [5600.0, 150.0], [2000.0, 1150.0], [1.10, 1.3]),
    main(["south", "temperate", "arch"], [8300.0, 4100.0], [1700.0, 850.0], [0.66, 1.0]),
    main(["ice", "polar", "tower"], [-5600.0, 6800.0], [1900.0, 740.0], [1.40, 1.7]),
];

/// One of middle size for most belts, far from the first: x, z, half length and width, uplift.
const MIDDLE: [([f32; 2], [f32; 2], f32); 6] = [
    ([-9300.0, -6150.0], [900.0, 480.0], 0.45),
    ([10_600.0, -3700.0], [900.0, 650.0], 0.40),
    ([-3300.0, 700.0], [1000.0, 700.0], 0.50),
    ([1500.0, 2550.0], [1050.0, 560.0], 0.35),
    ([-9900.0, 2500.0], [950.0, 650.0], 0.42),
    ([-1300.0, 4300.0], [950.0, 600.0], 0.45),
];

fn massifs(seed: u32) -> Vec<Massif> {
    let r = |k: usize, d: i32| draw(k as i32, d, seed ^ 0x51AB);
    let mut out = Vec::new();
    let large = MAINS.iter().map(|m| (m.at, m.half, m.uplift)).chain(MIDDLE);
    for (k, (at, half, uplift)) in large.enumerate() {
        let off = |d: i32, far: f32| far * (2.0 * r(k, d) - 1.0);
        let block = Massif {
            at: [at[0] + off(0, 500.0), at[1] + off(1, 120.0)],
            half: [half[0] * (0.95 + 0.15 * r(k, 2)), half[1] * (0.95 + 0.15 * r(k, 3))],
            axis: off(4, 0.22),
            uplift: uplift * (0.92 + 0.16 * r(k, 5)),
        };
        out.push(block);
        if k >= MAINS.len() {
            continue;
        }
        // A shoulder at either end breaks the oval of a main island.
        for (e, east) in [(0, -1.0), (1, 1.0)] {
            let s = 100 + 2 * k + e;
            let size = half[1] * (0.55 + 0.3 * r(s, 0));
            out.push(Massif {
                at: [block.at[0] + east * half[0] * (0.7 + 0.4 * r(s, 1)), block.at[1] + half[1] * 1.1 * (2.0 * r(s, 2) - 1.0)],
                half: [size * 1.4, size],
                axis: r(s, 3) * PI,
                uplift: uplift * (0.45 + 0.35 * r(s, 4)),
            });
        }
        for e in 0..6 {
            let s = 200 + 10 * k + e;
            let (angle, far) = ((e as f32 + r(s, 0)) * TAU / 6.0, 2.3 + 0.8 * r(s, 1));
            let size = 180.0 + 260.0 * r(s, 2);
            out.push(Massif {
                at: [block.at[0] + angle.cos() * far * half[0] * 0.85, block.at[1] + angle.sin() * far * half[1].max(700.0)],
                half: [size * (1.0 + 0.8 * r(s, 3)), size],
                axis: r(s, 4) * PI,
                uplift: 0.18 + 0.25 * r(s, 5),
            });
        }
    }
    // Stepping stones everywhere between.
    for k in 400..470 {
        let size = 130.0 + 380.0 * r(k, 2) * r(k, 3);
        out.push(Massif {
            at: [(r(k, 0) - 0.5) * 2.0 * (SHORES - 700.0), (r(k, 1) - 0.5) * 2.0 * (POLEWARD - 500.0)],
            half: [size * (1.0 + r(k, 4)), size],
            axis: r(k, 5) * PI,
            uplift: 0.12 + 0.28 * r(k, 6),
        });
    }
    out
}

/// Factor on the steepest slope that the rock of a place holds: young mountains stand steeper.
pub fn ruggedness(x: f32, z: f32) -> f32 {
    MAINS.iter().fold(1.0, |most: f32, m| {
        let d = (gap(m.at[0], x) / m.half[0]).hypot((z - m.at[1]) / m.half[1]);
        most.max(1.0 + (m.steep - 1.0) * (1.0 - smoothstep(0.7, 1.7, d)))
    })
}

/// Relative uplift, 1 under the main range, 0 at sea.
pub fn uplift(n: usize, seed: u32) -> Grid {
    let blocks = massifs(seed);
    Grid::from_fn(n, |x, z| {
        let warp = |s: u32| 900.0 * fbm(x, z, 3000.0, 4, seed ^ s);
        let (wx, wz) = (warp(11), warp(12));
        let mut sum = 0.0_f32;
        for b in &blocks {
            let (dx, dz) = (gap(b.at[0], x) + wx, z + wz - b.at[1]);
            let (s, c) = b.axis.sin_cos();
            let u = (dx * c + dz * s) / b.half[0];
            let v = (dz * c - dx * s) / b.half[1];
            let d = (u * u + v * v).sqrt();
            // A mountain core on a wide low shelf, whose hills become the coastal lowlands.
            let core = b.uplift * (1.0 - smoothstep(0.05, 1.0, d)).powf(2.0);
            let body = core + LOWLAND * (1.0 - smoothstep(0.9, 1.9, d));
            sum = sum.max(body) + 0.2 * sum.min(body);
        }
        // Bent, so that no coast follows a straight line; the bends stay within the limits.
        let bend = 300.0 * fbm(x, z, 1600.0, 3, seed ^ 14);
        let edge = (1.0 - smoothstep(SHORES - 1000.0, SHORES - 300.0, x.abs() + bend))
            * (1.0 - smoothstep(POLEWARD - 700.0, POLEWARD - 150.0, z.abs() + 0.5 * bend));
        let rough = 1.0 + 0.9 * fbm(x, z, 1300.0, 4, seed ^ 13);
        if x.abs() > SHORES || z.abs() > POLEWARD { -0.016 } else { (sum * rough - 0.016) * edge }
    })
}
