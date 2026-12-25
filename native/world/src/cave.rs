//! A cave in the side of a hill: where it fits, its rock as distances on a grid, and the daylight in it.
//!
//! It is worked out in its own frame: `along` into the hill, `aside`, and `up` from the sill of the
//! mouth. Drawing, walls and floor all follow from one grid of distances, positive in the rock.
//! Every size is chosen by eye.
use std::f32::consts::{PI, TAU};

use rayon::prelude::*;

use crate::grid::{hash, smoothstep};

/// Side of the cells of the rock, and of those of the daylight, in meters.
pub const CELL: f32 = 0.25;
pub const LIGHT_CELL: f32 = 1.0;
/// The first corner of the grids, and their size, in meters.
pub const LOW: [f32; 3] = [-8.0, -19.0, -6.0];
const SIZE: [f32; 3] = [92.0, 38.0, 17.0];
pub const CELLS: [usize; 3] = [(SIZE[0] / CELL) as usize + 1, (SIZE[1] / CELL) as usize + 1, (SIZE[2] / CELL) as usize + 1];
pub const LIGHTS: [usize; 3] = [SIZE[0] as usize, SIZE[1] as usize, SIZE[2] as usize];

/// The passage: along, aside, floor, half width and height at each of its bends.
const WAY: [[f32; 5]; 7] = [
    [-6.0, 0.0, -0.1, 2.9, 4.4],
    [3.0, 0.0, 0.0, 2.4, 3.8],
    [12.0, 3.5, -0.5, 1.9, 3.2],
    [19.0, -3.5, -1.4, 1.8, 3.0],
    [28.0, -5.0, -2.3, 2.1, 3.3],
    [35.0, 0.0, -2.9, 2.5, 3.8],
    [42.0, 0.0, -3.0, 2.6, 4.0],
];
/// The hall: its middle, floor, radius and height.
pub const HALL: [f32; 3] = [53.0, 0.0, -3.0];
pub const HALL_RADIUS: f32 = 15.0;
const HALL_HEIGHT: f32 = 10.0;
/// Radius about the middle that is free but for the pillars.
pub const ARENA: f32 = 11.5;
/// Pillars: turn from the way in, in degrees, distance from the middle and radius.
const PILLARS: [[f32; 3]; 6] = [[38.0, 8.4, 1.15], [92.0, 7.6, 1.45], [140.0, 9.0, 1.0], [214.0, 8.2, 1.35], [262.0, 8.8, 1.0], [318.0, 7.9, 1.5]];
/// Niches in the wall of the hall: turn, radius and height.
const NICHES: [[f32; 3]; 5] = [[58.0, 2.6, 2.8], [112.0, 2.0, 2.2], [148.0, 2.4, 2.6], [238.0, 2.8, 3.0], [296.0, 2.2, 2.4]];
/// The small chamber behind the hall and the neck that leads to it: half width and height.
pub const CHAMBER: [f32; 3] = [76.0, 0.0, -3.0];
const CHAMBER_SIZE: [f32; 2] = [4.6, 4.4];
const NECK: [f32; 2] = [1.25, 2.6];
/// Where the slab stands that shuts the neck.
pub const DOOR: f32 = 69.4;

pub fn hash3(x: i32, y: i32, z: i32, seed: u32) -> f32 {
    (hash(x, z, seed ^ (y as u32).wrapping_mul(0x27D4_EB2F)) >> 8) as f32 / 16_777_216.0
}

/// Smooth random values in `[-1, 1]`, one feature per unit.
fn noise(p: [f32; 3], seed: u32) -> f32 {
    let i = p.map(f32::floor);
    let f = [0, 1, 2].map(|k| p[k] - i[k]);
    let s = f.map(|t| t * t * (3.0 - 2.0 * t));
    let mut sum = 0.0;
    for c in 0..8 {
        let d = [c & 1, c >> 1 & 1, c >> 2 & 1];
        let w: f32 = (0..3).map(|k| if d[k] == 1 { s[k] } else { 1.0 - s[k] }).product();
        sum += w * hash3(i[0] as i32 + d[0], i[1] as i32 + d[1], i[2] as i32 + d[2], seed);
    }
    2.0 * sum - 1.0
}

fn fbm(p: [f32; 3], length: f32, octaves: u32, seed: u32) -> f32 {
    (0..octaves).map(|o| 0.5_f32.powi(o as i32 + 1) * noise(p.map(|v| v / length * 2.03_f32.powi(o as i32)), seed + o)).sum()
}

/// The larger of two distances, rounded over `k` meters where they meet.
fn smax(a: f32, b: f32, k: f32) -> f32 {
    let h = (k - (a - b).abs()).max(0.0) / k;
    a.max(b) + h * h * k * 0.25
}

fn smin(a: f32, b: f32, k: f32) -> f32 {
    -smax(-a, -b, k)
}

fn turned(degrees: f32, far: f32) -> [f32; 2] {
    let (s, c) = (degrees * PI / 180.0).sin_cos();
    [HALL[0] - c * far, HALL[1] + s * far]
}

/// The floor under a place, over its mean level.
fn bumps(a: f32, s: f32) -> f32 {
    let calm = smoothstep(-1.0, 6.0, a);
    (0.55 * fbm([a, 0.0, s], 7.0, 2, 71) + 0.22 * fbm([a, 3.0, s], 1.9, 2, 73)) * calm
}

/// An arched hollow, negative inside: `q` from its middle line, `v` over its floor.
fn arch(q: f32, v: f32, half: f32, height: f32) -> f32 {
    let spring = 0.42 * height;
    let over = (v - spring).max(0.0) * half / (height - spring);
    smax(q.hypot(over) - half, -v, 0.35)
}

/// A dome over a round floor, steep at its foot.
fn dome(q: f32, v: f32, radius: f32, height: f32) -> f32 {
    let (x, y) = (q / radius, v.max(0.0) / height);
    let r = (x.powf(2.6) + y.powf(2.6)).powf(1.0 / 2.6);
    let share = y * y / (x * x + y * y).max(1e-4);
    smax((r - 1.0) * (radius + (height - radius) * share), -v, 0.5)
}

/// A block fallen from the roof: its middle, half sizes and turn.
struct Block {
    at: [f32; 3],
    half: [f32; 3],
    yaw: f32,
    lean: f32,
}

fn blocks() -> Vec<Block> {
    let r = |k: usize, d: i32| hash3(k as i32, d, 5, 911);
    (0..22)
        .filter_map(|k| {
            // Along the walls, clear of the way in and of the neck.
            let angle = 360.0 * (k as f32 + 0.8 * r(k, 0)) / 22.0;
            if (angle % 180.0).min(180.0 - angle % 180.0) < 24.0 {
                return None;
            }
            let half = 0.4 + 0.8 * r(k, 1) * r(k, 2);
            let [a, s] = turned(angle, ARENA + 0.9 + 1.4 * r(k, 3));
            let half = [half * (0.8 + 0.6 * r(k, 4)), half * (0.55 + 0.4 * r(k, 5)), half];
            Some(Block { at: [a, s, HALL[2] + bumps(a, s) + 0.55 * half[1]], half, yaw: r(k, 6) * PI, lean: 0.7 * (r(k, 7) - 0.5) })
        })
        .chain(rubble())
        .collect()
}

/// Small blocks along the walls of the passage.
fn rubble() -> impl Iterator<Item = Block> {
    let r = |k: usize, d: i32| hash3(k as i32, d, 6, 911);
    (0..34).map(move |k| {
        let along = 1.5 + 5.0 * (k as f32 + r(k, 0)) / 34.0;
        let (w, share) = (along as usize - 1, along.fract());
        let at = [0, 1, 2, 3].map(|i| WAY[w][i] + (WAY[w + 1][i] - WAY[w][i]) * share);
        let half = 0.13 + 0.22 * r(k, 1) * r(k, 2);
        // Measured across the way, which runs askew.
        let askew = ((WAY[w + 1][1] - WAY[w][1]) / (WAY[w + 1][0] - WAY[w][0])).hypot(1.0);
        let s = at[1] + (at[3] + 0.1) * askew * if r(k, 3) < 0.5 { -1.0 } else { 1.0 };
        let half = [half * (0.8 + 0.7 * r(k, 4)), half * (0.55 + 0.4 * r(k, 5)), half];
        Block { at: [at[0], s, at[2] + bumps(at[0], s) + 0.4 * half[1]], half, yaw: r(k, 6) * PI, lean: 0.8 * (r(k, 7) - 0.5) }
    })
}

impl Block {
    fn distance(&self, p: [f32; 3]) -> f32 {
        let d = [0, 1, 2].map(|k| p[k] - self.at[k]);
        let (s, c) = self.yaw.sin_cos();
        let (x, z) = (d[0] * c + d[1] * s, d[1] * c - d[0] * s);
        let (s, c) = self.lean.sin_cos();
        let (x, y) = (x * c + d[2] * s, d[2] * c - x * s);
        let q = [x.abs() - self.half[0], y.abs() - self.half[1], z.abs() - self.half[2]].map(|v| v + 0.12);
        q.iter().map(|v| v.max(0.0).powi(2)).sum::<f32>().sqrt() + q[0].max(q[1]).max(q[2]).min(0.0) - 0.12
    }
}

/// The hollow, negative in its air, in meters from the rock; `[along, aside, up]`.
fn hollow(p: [f32; 3], fallen: &[Block]) -> f32 {
    let [a, s, h] = p;
    let bump = bumps(a, s);
    let (mut air, mut level, mut near) = (f32::MAX, 0.0, f32::MAX);
    let mut join = |d: f32, floor: f32, k: f32| {
        if d < near {
            (near, level) = (d, floor);
        }
        air = if air == f32::MAX { d } else { smin(air, d, k) };
    };
    for w in WAY.windows(2) {
        let [f, t] = [w[0], w[1]];
        let (da, ds) = (t[0] - f[0], t[1] - f[1]);
        let k = (((a - f[0]) * da + (s - f[1]) * ds) / (da * da + ds * ds)).clamp(0.0, 1.0);
        let at = [0, 1, 2, 3, 4].map(|i| f[i] + (t[i] - f[i]) * k);
        let half = at[3] + 0.35 * noise([a / 2.7, 0.0, s / 2.4], 71);
        join(arch((a - at[0]).hypot(s - at[1]), h - at[2] - bump, half, at[4]), at[2], 0.8);
    }
    let v = h - HALL[2] - bump;
    let from = |c: [f32; 2]| (a - c[0]).hypot(s - c[1]);
    let wide = HALL_RADIUS + 1.3 * noise([a / 7.0, 0.0, s / 7.0], 31);
    join(dome(from([HALL[0], HALL[1]]), v, wide, HALL_HEIGHT), HALL[2], 0.8);
    for [turn, radius, height] in NICHES {
        join(dome(from(turned(turn, HALL_RADIUS + 0.4)), v, radius, height), HALL[2], 0.9);
    }
    let neck = (a - a.clamp(HALL[0] + 12.0, CHAMBER[0])).hypot(s);
    join(arch(neck, v, NECK[0], NECK[1]), HALL[2], 0.5);
    join(dome(from([CHAMBER[0], CHAMBER[1]]), v, CHAMBER_SIZE[0], CHAMBER_SIZE[1]), HALL[2], 0.6);
    for [turn, far, radius] in PILLARS {
        let waist = 0.85 + 0.75 * ((v - 4.4) / 5.0).powi(2);
        air = smax(air, radius * waist.min(2.2) - from(turned(turn, far)), 0.7);
    }
    if air.abs() < 2.0 {
        // Folds, knobs and ledges of the walls; the floor is trodden flat, the neck is hewn.
        let wall = smoothstep(0.1, 1.4, h - level - bump) * if a > HALL[0] + 13.0 && a < DOOR + 2.0 { 0.25 } else { 1.0 };
        let ledge = noise([a / 9.0, h * 1.5 + 0.8 * noise([a / 5.0, 0.0, s / 5.0], 41), s / 9.0], 43);
        air += wall * (0.95 * fbm(p, 4.2, 2, 51) + 0.36 * fbm(p, 1.15, 2, 57) + 0.13 * ledge);
    }
    for b in fallen {
        let reach = b.half[0] + b.half[1] + b.half[2];
        if (a - b.at[0]).abs() < reach + 1.0 && (s - b.at[1]).abs() < reach + 1.0 {
            air = smax(air, -b.distance(p) - 0.10 * noise(p.map(|v| v * 1.7), 61), 0.12);
        }
    }
    air
}

/// The cave of a world.
pub struct Cave {
    /// Sill of the mouth, x, y and z, and the way into the hill, x and z.
    pub mouth: [f32; 3],
    pub inward: [f32; 2],
    /// 1, or -1 for a cave that is mirrored.
    pub side: f32,
    /// Distance to the rock at the corners of the cells: positive in the rock, negative in the air.
    rock: Vec<f32>,
    /// Share of the light of the sky, by cell.
    pub light: Vec<f32>,
}

impl Cave {
    /// Whether the cave fits at a place that is entered towards `inward`, and how well: less is better.
    fn fits(land: &impl Fn(f32, f32) -> f32, wet: &impl Fn(f32, f32) -> f32, at: [f32; 2], inward: [f32; 2], side: f32, given: bool) -> Option<f32> {
        let y = land(at[0], at[1]);
        let frame = Self { mouth: [at[0], y, at[1]], inward, side, rock: Vec::new(), light: Vec::new() };
        let ground = |a: f32, s: f32| {
            let [x, _, z] = frame.world([a, s, 0.0]);
            land(x, z) - y
        };
        // The slope at the mouth, along and across; the way up to it.
        let rise = (ground(4.0, 0.0) - ground(-4.0, 0.0)) / 8.0;
        let tilt = (ground(0.0, 4.0) - ground(0.0, -4.0)) / 8.0;
        let before = (ground(-4.0, 0.0) - ground(-16.0, 0.0)) / 12.0;
        // About a place that was made ready the ground before it is level, and it may lean aside.
        let (least, lean, low) = if given { (0.25, 0.8, -0.2) } else { (0.5, 0.25, 0.0) };
        if !(least..1.3).contains(&rise) || tilt.abs() > lean || !(low..0.85).contains(&before) || y < 6.0 {
            return None;
        }
        // Rock enough over the roof all the way.
        let mut cover = f32::MAX;
        for w in &WAY[2..] {
            for aside in [-w[3] - 1.0, 0.0, w[3] + 1.0] {
                cover = cover.min(ground(w[0], w[1] + aside) - w[2] - w[4] - 1.2);
            }
        }
        for k in 0..24 {
            let (s, c) = (k as f32 * TAU / 24.0).sin_cos();
            cover = cover.min(ground(HALL[0] + 18.0 * c, 18.0 * s) - HALL[2] - 7.0);
            cover = cover.min(ground(HALL[0] + 8.0 * c, 8.0 * s) - HALL[2] - HALL_HEIGHT);
            cover = cover.min(ground(CHAMBER[0] + 7.0 * c, 7.0 * s) - CHAMBER[2] - CHAMBER_SIZE[1]);
        }
        let damp = (0..20).map(|k| frame.world([k as f32 * 4.0 - 6.0, 0.0, 0.0])).map(|p| wet(p[0], p[2])).fold(0.0, f32::max);
        (cover > 2.0 && damp < 0.6).then_some(6.0 * (rise - 0.85).abs() + 8.0 * tilt.abs() + 4.0 * (before - 0.35).max(0.0))
    }

    /// The best place about `top` for a cave: sill, way in and side. `trees` counts those at a place.
    pub fn find(
        land: impl Fn(f32, f32) -> f32 + Sync,
        wet: impl Fn(f32, f32) -> f32 + Sync,
        trees: impl Fn(f32, f32) -> usize + Sync,
        top: [f32; 2],
    ) -> Option<([f32; 2], [f32; 2], f32)> {
        let sites: Vec<_> = (0..9000)
            .into_par_iter()
            .filter_map(|k| {
                let far = 95.0 + 405.0 * (k as f32 / 9000.0).sqrt();
                let (s, c) = (k as f32 * 2.4).sin_cos();
                let at = [top[0] + c * far, top[1] + s * far];
                let g = |d: f32| [(land(at[0] + d, at[1]) - land(at[0] - d, at[1])) / (2.0 * d), (land(at[0], at[1] + d) - land(at[0], at[1] - d)) / (2.0 * d)];
                let up = g(6.0);
                let long = up[0].hypot(up[1]);
                if long < 0.45 {
                    return None;
                }
                let inward = [up[0] / long, up[1] / long];
                let best = [1.0, -1.0].into_iter().filter_map(|side| Some((Self::fits(&land, &wet, at, inward, side, false)?, side))).min_by(|a, b| a.0.total_cmp(&b.0))?;
                let worth = best.0 + far / 80.0 + 0.8 * trees(at[0] - inward[0] * 2.0, at[1] - inward[1] * 2.0) as f32;
                Some((worth, k, at, inward, best.1))
            })
            .collect();
        sites.into_iter().min_by(|a, b| (a.0, a.1).partial_cmp(&(b.0, b.1)).unwrap_or(std::cmp::Ordering::Equal)).map(|s| (s.2, s.3, s.4))
    }

    /// The best sill close to a threshold that the world tells of, entered about the way it tells.
    pub fn find_at(
        land: impl Fn(f32, f32) -> f32 + Sync,
        wet: impl Fn(f32, f32) -> f32 + Sync,
        place: [f32; 2],
        inward: [f32; 2],
    ) -> Option<([f32; 2], [f32; 2], f32)> {
        let tries = (0..13 * 25 * 13 * 2).into_par_iter().filter_map(|k| {
            let (a, s) = ((k % 13) as f32 - 3.0, (k / 13 % 25) as f32 - 12.0);
            let turn = ((k / 325 % 13) as f32 - 6.0) * 6.0;
            let side = if k / 4225 == 0 { 1.0 } else { -1.0 };
            let at = [place[0] + a * inward[0] - s * inward[1], place[1] + a * inward[1] + s * inward[0]];
            let (sn, c) = (turn * PI / 180.0).sin_cos();
            let way = [inward[0] * c - inward[1] * sn, inward[1] * c + inward[0] * sn];
            let worth = Self::fits(&land, &wet, at, way, side, true)? + 0.12 * a.hypot(s) + turn.abs() / 40.0;
            Some((worth, k, at, way, side))
        });
        tries.min_by(|a, b| a.0.total_cmp(&b.0).then(a.1.cmp(&b.1))).map(|t| (t.2, t.3, t.4))
    }

    pub fn new(land: impl Fn(f32, f32) -> f32 + Sync, at: [f32; 2], inward: [f32; 2], side: f32) -> Self {
        let fallen = blocks();
        let [n, m, _] = CELLS;
        let rock = (0..CELLS.iter().product())
            .into_par_iter()
            .map(|k| {
                let c = [k % n, k / n % m, k / (n * m)];
                hollow([0, 1, 2].map(|i| LOW[i] + c[i] as f32 * CELL), &fallen)
            })
            .collect();
        let mut out = Self { mouth: [at[0], land(at[0], at[1]), at[1]], inward, side, rock, light: Vec::new() };
        out.light = out.daylight(&land);
        out
    }

    /// The place in the frame of the cave: along, aside and up.
    pub fn local(&self, [x, y, z]: [f32; 3]) -> [f32; 3] {
        let (dx, dz) = (x - self.mouth[0], z - self.mouth[2]);
        let [c, s] = self.inward;
        [dx * c + dz * s, (dz * c - dx * s) * self.side, y - self.mouth[1]]
    }

    pub fn world(&self, [a, s, h]: [f32; 3]) -> [f32; 3] {
        let v = self.way([a, s, h]);
        [self.mouth[0] + v[0], self.mouth[1] + v[1], self.mouth[2] + v[2]]
    }

    /// A direction of the frame, in the world.
    pub fn way(&self, [a, s, h]: [f32; 3]) -> [f32; 3] {
        let [c, d] = self.inward;
        let s = s * self.side;
        [a * c - s * d, h, a * d + s * c]
    }

    /// Whether a place of the frame lies on the grid, `margin` meters from its edge.
    pub fn covers(p: [f32; 3], margin: f32) -> bool {
        (0..3).all(|k| p[k] > LOW[k] + margin && p[k] < LOW[k] + SIZE[k] - margin)
    }

    pub fn corner(&self, [i, j, k]: [usize; 3]) -> f32 {
        self.rock[(k * CELLS[1] + j) * CELLS[0] + i]
    }

    /// Distance to the rock at a place of the frame, negative in the air; rock off the grid.
    pub fn distance(&self, p: [f32; 3]) -> f32 {
        if !Self::covers(p, 0.0) {
            return 9.0;
        }
        let u = [0, 1, 2].map(|k| (p[k] - LOW[k]) / CELL);
        let i = [0, 1, 2].map(|k| (u[k] as usize).min(CELLS[k] - 2));
        let f = [0, 1, 2].map(|k| u[k] - i[k] as f32);
        (0..8)
            .map(|c| {
                let d = [c & 1, c >> 1 & 1, c >> 2 & 1];
                let w: f32 = (0..3).map(|k| if d[k] == 1 { f[k] } else { 1.0 - f[k] }).product();
                w * self.corner([i[0] + d[0], i[1] + d[1], i[2] + d[2]])
            })
            .sum()
    }

    /// Way from the air into the rock at a place of the frame, one meter long.
    pub fn slope(&self, p: [f32; 3]) -> [f32; 3] {
        let e = 0.3;
        let g = [0, 1, 2].map(|k| {
            let at = |d: f32| self.distance(std::array::from_fn(|i| if i == k { p[i] + d } else { p[i] }));
            at(e) - at(-e)
        });
        let long = g.iter().map(|v| v * v).sum::<f32>().sqrt().max(1e-6);
        g.map(|v| v / long)
    }

    /// The first rock below a place of the frame, no farther than `deep` meters.
    pub fn below(&self, p: [f32; 3], deep: f32) -> Option<f32> {
        const STEP: f32 = 0.1;
        let at = |h: f32| self.distance([p[0], p[1], h]);
        let mut before = at(p[2]);
        for k in 1..=(deep / STEP) as i32 {
            let h = p[2] - k as f32 * STEP;
            let now = at(h);
            if now >= 0.0 {
                return Some(h + STEP * now / (now - before.min(-1e-4)));
            }
            before = now;
        }
        None
    }

    /// The floor for feet at a place of the frame, who step up onto what is low.
    pub fn floor(&self, [a, s, h]: [f32; 3]) -> Option<f32> {
        const STEP: f32 = 0.5;
        // From the height of the knee, or from the first air above when the feet are in the rock.
        let knee = (0..40).map(|k| h + STEP + k as f32 * 0.1).find(|v| self.distance([a, s, *v]) < 0.0);
        knee.and_then(|v| self.below([a, s, v], v - LOW[2]))
    }

    /// Light of the sky in the cave, by diffusion from the open air: walls give back a part of it.
    fn daylight(&self, land: &impl Fn(f32, f32) -> f32) -> Vec<f32> {
        let [n, m, l] = LIGHTS;
        let at = |i: usize, j: usize, k: usize| [i, j, k].map(|v| (v as f32 + 0.5) * LIGHT_CELL);
        // Over the ground, in the air of the cave, or in the rock.
        let kinds: Vec<(u8, f32)> = (0..n * m * l)
            .map(|c| {
                let q = at(c % n, c / n % m, c / (n * m));
                let p = [0, 1, 2].map(|k| LOW[k] + q[k]);
                let w = self.world(p);
                let over = w[1] - land(w[0], w[2]);
                (if over > 0.0 { 2 } else { u8::from(self.distance(p) < 0.15) }, over)
            })
            .collect();
        let mut v: Vec<f32> = kinds.iter().map(|k| if k.0 == 2 { 1.0 } else { 0.0 }).collect();
        let steps = [1, n, n * m];
        let inner = |c: usize| {
            let q = [c % n, c / n % m, c / (n * m)];
            (0..3).all(|k| q[k] > 0 && q[k] + 1 < LIGHTS[k])
        };
        for turn in 0..260 {
            for c in 0..v.len() {
                let c = if turn % 2 == 0 { c } else { v.len() - 1 - c };
                if kinds[c].0 == 1 && inner(c) {
                    let sum: f32 = steps.iter().flat_map(|s| [c - s, c + s]).map(|o| if kinds[o].0 == 0 { 0.3 * v[c] } else { v[o] }).sum();
                    v[c] = sum / 6.0 * 0.99;
                }
            }
        }
        // The rock takes the light of the air next to it, so that no wall darkens halfway to a cell.
        for _ in 0..2 {
            let from = v.clone();
            for c in (0..v.len()).filter(|c| kinds[*c].0 == 0 && inner(*c)) {
                let near: Vec<f32> = (0..27)
                    .map(|d| (c as isize + (d % 3 - 1) + (d / 3 % 3 - 1) * n as isize + (d / 9 - 1) * (n * m) as isize) as usize)
                    .filter(|o| kinds[*o].0 == 1 || kinds[*o].0 == 0 && from[*o] > 0.0)
                    .map(|o| from[o])
                    .collect();
                if v[c] == 0.0 && !near.is_empty() {
                    v[c] = near.iter().sum::<f32>() / near.len() as f32;
                } else if near.is_empty() && kinds[c].1 > -3.0 {
                    v[c] = 1.0;
                }
            }
        }
        v
    }

    /// Share of the light of the sky at a place of the frame, 1 off the grid; as `daylight` in the shaders.
    pub fn light_at(&self, p: [f32; 3]) -> f32 {
        let u = [0, 1, 2].map(|k| (p[k] - LOW[k]) / LIGHT_CELL - 0.5);
        if (0..3).any(|k| u[k] < 0.0 || u[k] >= (LIGHTS[k] - 1) as f32) {
            return 1.0;
        }
        let i = u.map(|v| v as usize);
        (0..8)
            .map(|c| {
                let d = [c & 1, c >> 1 & 1, c >> 2 & 1];
                let w: f32 = (0..3).map(|k| if d[k] == 1 { u[k].fract() } else { 1.0 - u[k].fract() }).product();
                w * self.light[((i[2] + d[2]) * LIGHTS[1] + i[1] + d[1]) * LIGHTS[0] + i[0] + d[0]]
            })
            .sum()
    }

    /// Feet and radii of the pillars, in the frame.
    pub fn pillars(&self) -> Vec<([f32; 3], f32)> {
        PILLARS.iter().map(|[turn, far, r]| { let [a, s] = turned(*turn, *far); ([a, s, self.floor([a + r + 0.5, s, HALL[2]]).unwrap_or(HALL[2])], r * 1.35) }).collect()
    }

    /// Mean level of the floor under a place of the frame.
    pub fn level(a: f32, s: f32) -> f32 {
        let near = |w: &[[f32; 5]]| {
            let (da, ds) = (w[1][0] - w[0][0], w[1][1] - w[0][1]);
            let k = (((a - w[0][0]) * da + (s - w[0][1]) * ds) / (da * da + ds * ds)).clamp(0.0, 1.0);
            ((a - w[0][0] - da * k).hypot(s - w[0][1] - ds * k), w[0][2] + (w[1][2] - w[0][2]) * k)
        };
        if a > WAY[6][0] { HALL[2] } else { WAY.windows(2).map(near).min_by(|p, q| p.0.total_cmp(&q.0)).map_or(HALL[2], |n| n.1) }
    }

    /// The middle line of the passage, in the frame.
    pub fn passage() -> impl Iterator<Item = [f32; 3]> {
        WAY.iter().map(|w| [w[0], w[1], w[2]])
    }

    /// The walls as a mesh: points of the frame and triangles, clockwise seen from the air. `keep` tells which
    /// places are wanted.
    pub fn surface(&self, keep: impl Fn([f32; 3]) -> bool) -> (Vec<[f32; 3]>, Vec<[u32; 3]>) {
        let [n, m, l] = CELLS;
        let mut own = vec![u32::MAX; n * m * l];
        let index = |c: [usize; 3]| (c[2] * m + c[1]) * n + c[0];
        let mut points: Vec<[f32; 3]> = Vec::new();
        for c in (0..l - 1).flat_map(|k| (0..m - 1).flat_map(move |j| (0..n - 1).map(move |i| [i, j, k]))) {
            let v: [f32; 8] = std::array::from_fn(|q| self.corner([c[0] + (q & 1), c[1] + (q >> 1 & 1), c[2] + (q >> 2 & 1)]));
            let inside = v.iter().filter(|v| **v < 0.0).count();
            if inside == 0 || inside == 8 {
                continue;
            }
            // The mean of the places where the surface crosses the edges of the cell.
            let (mut sum, mut count) = ([0.0; 3], 0.0);
            for q in 0..8_usize {
                for axis in (0..3).filter(|x| q >> x & 1 == 0) {
                    let (a, b) = (v[q], v[q | 1 << axis]);
                    if (a < 0.0) != (b < 0.0) {
                        for (x, sum) in sum.iter_mut().enumerate() {
                            *sum += if x == axis { a / (a - b) } else { (q >> x & 1) as f32 };
                        }
                        count += 1.0;
                    }
                }
            }
            let p = [0, 1, 2].map(|x| LOW[x] + (c[x] as f32 + sum[x] / count) * CELL);
            if keep(p) {
                own[index(c)] = points.len() as u32;
                points.push(p);
            }
        }
        let mut triangles = Vec::new();
        for c in (1..l - 1).flat_map(|k| (1..m - 1).flat_map(move |j| (1..n - 1).map(move |i| [i, j, k]))) {
            for axis in 0..3 {
                let mut next = c;
                next[axis] += 1;
                let (a, b) = (self.corner(c) < 0.0, self.corner(next) < 0.0);
                if a == b {
                    continue;
                }
                let (u, v) = ((axis + 1) % 3, (axis + 2) % 3);
                let quad = [(0, 0), (1, 0), (1, 1), (0, 1)].map(|(p, q)| {
                    let mut o = c;
                    o[u] -= p;
                    o[v] -= q;
                    own[index(o)]
                });
                if quad.contains(&u32::MAX) {
                    continue;
                }
                let [p, q, r, s] = if a { quad } else { [quad[3], quad[2], quad[1], quad[0]] };
                triangles.extend([[p, q, r], [p, r, s]]);
            }
        }
        (points, triangles)
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    /// A hill with a round top at the origin.
    fn hill(x: f32, z: f32) -> f32 {
        330.0 - 0.75 * ((x * x + z * z + 3600.0).sqrt() - 60.0) + 1.5 * (x / 31.0).sin()
    }

    fn cave() -> Cave {
        let (at, inward, side) = Cave::find(hill, |_, _| 0.1, |_, _| 0, [0.0, 0.0]).expect("room for a cave");
        Cave::new(hill, at, inward, side)
    }

    #[test]
    fn a_threshold_that_is_told_is_used() {
        // A level place cut into the slope, which leans aside.
        let ground = |x: f32, z: f32| if x < 0.0 { 40.0 } else { 40.0 + 0.62 * x + 0.35 * z.clamp(-30.0, 30.0) * (x / 6.0).min(1.0) };
        let (at, way, side) = Cave::find_at(ground, |_, _| 0.1, [0.0, 0.0], [1.0, 0.0]).expect("room behind the threshold");
        assert!(at[0].hypot(at[1]) < 15.5 && way[0] > 0.8, "{at:?} {way:?}");
        let c = Cave::new(ground, at, way, side);
        assert!(c.light_at([HALL[0], HALL[1], HALL[2] + 1.6]) < 0.002);
    }

    #[test]
    fn frames_agree() {
        let c = cave();
        let p = [12.5, -3.0, 2.0];
        let q = c.local(c.world(p));
        assert!((0..3).all(|k| (p[k] - q[k]).abs() < 2e-3), "{q:?}");
    }

    #[test]
    fn one_can_walk_from_the_mouth_to_the_table() {
        let c = cave();
        let way: Vec<[f32; 3]> = Cave::passage().chain([HALL, [64.0, 0.0, -3.0], [71.0, 0.0, -3.0], CHAMBER]).collect();
        let mut h = c.floor([0.5, 0.0, 0.3]).expect("a floor at the mouth");
        for w in way.windows(2) {
            for k in 0..=60 {
                let t = k as f32 / 60.0;
                let p = [w[0][0] + (w[1][0] - w[0][0]) * t, w[0][1] + (w[1][1] - w[0][1]) * t];
                if p[0] < 0.5 {
                    continue;
                }
                let floor = c.floor([p[0], p[1], h]).expect("a floor all the way");
                assert!((floor - h).abs() < 0.45, "a step of {} at {p:?}", floor - h);
                h = floor;
                for up in [0.6, 1.2, 1.9] {
                    assert!(c.distance([p[0], p[1], h + up]) < -0.35, "narrow at {p:?}, {up} m up: {}", c.distance([p[0], p[1], h + up]));
                }
            }
        }
    }

    #[test]
    fn the_hill_covers_it() {
        let c = cave();
        let (points, triangles) = c.surface(|_| true);
        assert!(triangles.len() > 20_000);
        for p in points.iter().filter(|p| p[0] > 9.0) {
            let [x, y, z] = c.world(*p);
            assert!(hill(x, z) - y > 1.0, "thin at {p:?}: {}", hill(x, z) - y);
        }
    }

    #[test]
    fn walls_turn_clockwise_seen_from_the_air() {
        let c = cave();
        let (points, triangles) = c.surface(|_| true);
        let mut wrong = 0;
        for t in &triangles {
            let [a, b, d] = t.map(|k| points[k as usize]);
            let (u, v): ([f32; 3], [f32; 3]) = (std::array::from_fn(|k| b[k] - a[k]), std::array::from_fn(|k| d[k] - a[k]));
            let n = [u[1] * v[2] - u[2] * v[1], u[2] * v[0] - u[0] * v[2], u[0] * v[1] - u[1] * v[0]];
            let into = c.slope([0, 1, 2].map(|k| (a[k] + b[k] + d[k]) / 3.0));
            // The normal of the right hand looks into the rock.
            wrong += usize::from((0..3).map(|k| n[k] * into[k]).sum::<f32>() < 0.0);
        }
        assert!(wrong * 50 < triangles.len(), "{wrong} of {}", triangles.len());
    }

    #[test]
    fn the_hall_is_dark_and_out_of_sight() {
        let c = cave();
        let light = |p: [f32; 3]| c.light_at([p[0], p[1], p[2] + 1.6]);
        assert!(light([1.0, 0.0, 0.0]) > 0.25, "{}", light([1.0, 0.0, 0.0]));
        assert!(light(HALL) < 0.002, "{}", light(HALL));
        assert_eq!(c.light_at([-30.0, 0.0, 0.0]), 1.0);
        // No straight way from the mouth to the hall.
        for (s, h) in (-2..=2).flat_map(|s| (1..4).map(move |h| (s as f32, h as f32))) {
            for t in -2..=2 {
                let (a, b) = ([2.0, s, h], [44.0, t as f32, -1.4]);
                assert!((0..=300).any(|k| c.distance([0, 1, 2].map(|i| a[i] + (b[i] - a[i]) * k as f32 / 300.0)) > 0.0));
            }
        }
    }

    #[test]
    fn the_arena_is_free_but_for_the_pillars() {
        let c = cave();
        let pillars = c.pillars();
        for (i, j) in (-11..=11).flat_map(|i| (-11..=11).map(move |j| (i as f32, j as f32))) {
            let (a, s) = (HALL[0] + i, HALL[1] + j);
            if i.hypot(j) > ARENA || pillars.iter().any(|(p, r)| (a - p[0]).hypot(s - p[1]) < r + 0.3) {
                continue;
            }
            let floor = c.floor([a, s, HALL[2]]).expect("a floor");
            assert!((floor - HALL[2]).abs() < 0.8, "floor at {floor} at {i}, {j}");
            assert!(c.distance([a, s, floor + 1.0]) < -0.2, "blocked at {i}, {j}");
        }
    }
}
