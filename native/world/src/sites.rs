//! Special places: one on each main island, chosen by rule, with the ground made ready for what
//! stands there. Each can be reached on foot from a beach where a boat lands.
//!
//! The distances and weights are chosen by eye.
use std::collections::VecDeque;
use std::f32::consts::TAU;

use arbrume_ecosystem::TreeInfo;
use serde::{Deserialize, Serialize};

use crate::grid::{DEPTH, Grid, WIDTH, cell_of, fbm, gap, smoothstep, to_x, to_z, wrap};
use crate::ice::pack;
use crate::islands::{MAINS, Main};
use crate::landmark::Form;
use crate::water::Water;

/// Half the side of the level ground of a site, in meters, and the radius that covers its corners.
pub const LEVEL: f32 = 20.0;
const ROUND: f32 = 29.0;
/// Steepest ground of a way on foot, as rise over run.
const CLIMB: f32 = 0.6;
/// Radius of the world as it is drawn (`Horizon.radius`), and how far off a site should show.
const CURVE: f32 = 80_000.0;
const SEEN: f32 = 2500.0;
/// Height of the woods that may hide it, in meters.
const WOODS: f32 = 22.0;
/// From the floor of the crater to its rim, and the way from the middle to the crest.
const RIM: f32 = 78.0;
const CREST: f32 = 74.0;

/// A place of `world.json`.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct Site {
    /// The island: `first`, `boreal`, `dry`, `tropics`, `south` or `ice`.
    pub id: String,
    /// What marks it from afar: `cave`, `stump`, `needle`, `crater`, `arch` or `tower`.
    pub form: String,
    /// Kind of climate: `temperate`, `boreal`, `savanna`, `tropical` or `polar`.
    pub climate: String,
    /// Middle of the level ground; for the cave, the threshold of its entrance.
    pub place: [f32; 3],
    /// The way the place looks, a unit vector towards east and south: the hill or the landmark is behind.
    pub toward: [f32; 2],
    /// The landing from which one walks there.
    pub beach: [f32; 3],
    /// Foot of the landmark; for the cave, the summit of its hill.
    pub mark: [f32; 3],
    /// Height of the landmark over its foot, in meters; 0 for the cave.
    pub tall: f32,
}

/// Ways on foot from the landings, on cells of 8 m.
pub struct Ways {
    n: usize,
    /// Steps to the nearest landing, `u32::MAX` where there is no way, and the cell of that landing.
    steps: Vec<u32>,
    from: Vec<u32>,
}

fn around(k: usize, n: usize) -> impl Iterator<Item = usize> {
    let (i, j) = ((k % n) as i32, (k / n) as i32);
    [(1, 0), (-1, 0), (0, 1), (0, -1)].into_iter().filter_map(move |(di, dj)| {
        let b = j + dj;
        (b >= 0 && b < n as i32 / 2).then(|| b as usize * n + (i + di).rem_euclid(n as i32) as usize)
    })
}

/// The cells that hang together with `start` among those where `there` holds.
fn spread(start: usize, n: usize, there: impl Fn(usize) -> bool) -> Vec<usize> {
    let mut seen = vec![false; n * n / 2];
    seen[start] = true;
    let mut out = vec![start];
    let mut next = 0;
    while next < out.len() {
        for q in around(out[next], n) {
            if !seen[q] && there(q) {
                seen[q] = true;
                out.push(q);
            }
        }
        next += 1;
    }
    out
}

/// The open sea, deep enough for a boat, on cells of 32 m.
fn ocean(small: &Grid) -> Vec<bool> {
    let start = cell_of(0.5 * WIDTH - 40.0, 0.0, small.n);
    let mut out = vec![false; small.v.len()];
    spread(start, small.n, |k| small.v[k] < -1.0).into_iter().for_each(|k| out[k] = true);
    out
}

impl Ways {
    #[must_use]
    pub fn new(h: &Grid) -> Self {
        let small = h.reduced(h.n / 1024);
        let sea = ocean(&small);
        let walk = h.reduced(h.n / 4096);
        let (n, cell) = (walk.n, walk.cell());
        let landing = |k: usize| {
            let (x, z) = (to_x(k % n, cell), to_z(k / n, cell));
            let [a, b] = walk.gradient(k % n, k / n);
            (0.5..2.0).contains(&walk.v[k])
                && a.hypot(b) < 0.14
                && (0..8).any(|t| {
                    let (s, c) = (t as f32 * TAU / 8.0).sin_cos();
                    h.sample(x + 40.0 * c, z + 40.0 * s) < -1.0 && sea[cell_of(x + 48.0 * c, z + 48.0 * s, small.n)]
                })
        };
        let mut steps = vec![u32::MAX; walk.v.len()];
        let mut from = steps.clone();
        let mut queue = VecDeque::new();
        for k in (0..walk.v.len()).filter(|k| landing(*k)) {
            (steps[k], from[k]) = (0, k as u32);
            queue.push_back(k);
        }
        while let Some(k) = queue.pop_front() {
            for q in around(k, n) {
                if steps[q] == u32::MAX && walk.v[q] > 0.2 && (walk.v[q] - walk.v[k]).abs() < CLIMB * cell {
                    (steps[q], from[q]) = (steps[k] + 1, from[k]);
                    queue.push_back(q);
                }
            }
        }
        Self { n, steps, from }
    }

    /// The landing nearest to a place on foot, and the length of the way, in meters.
    #[must_use]
    pub fn to(&self, x: f32, z: f32) -> Option<([f32; 2], f32)> {
        let (k, cell) = (cell_of(x, z, self.n), WIDTH / self.n as f32);
        (self.steps[k] != u32::MAX).then(|| {
            let b = self.from[k] as usize;
            ([to_x(b % self.n, cell), to_z(b / self.n, cell)], self.steps[k] as f32 * cell)
        })
    }
}

impl Ways {
    /// The cells of 8 m that one can walk to from within `about` meters of a place, without a boat.
    #[must_use]
    pub fn walked(h: &Grid, from: [f32; 2], about: f32) -> Vec<bool> {
        let walk = h.reduced(h.n / 4096);
        let (n, cell) = (walk.n, walk.cell());
        let near = |k: usize| gap(from[0], to_x(k % n, cell)).hypot(to_z(k / n, cell) - from[1]) <= about.max(cell);
        let mut open: Vec<usize> = (0..walk.v.len()).filter(|k| near(*k) && walk.v[*k] > 0.2).collect();
        let mut seen = vec![false; walk.v.len()];
        open.iter().for_each(|k| seen[*k] = true);
        while let Some(k) = open.pop() {
            for q in around(k, n) {
                if !seen[q] && walk.v[q] > 0.2 && (walk.v[q] - walk.v[k]).abs() < CLIMB * cell {
                    seen[q] = true;
                    open.push(q);
                }
            }
        }
        seen
    }

    /// Share of the land under `within` meters from a place that one can walk to from there.
    #[must_use]
    pub fn share(h: &Grid, at: [f32; 2], within: f32) -> f32 {
        let walk = h.reduced(h.n / 1024);
        let (n, cell) = (walk.n, walk.cell());
        let near = |k: usize| gap(at[0], to_x(k % n, cell)).hypot(to_z(k / n, cell) - at[1]) < within && walk.v[k] > 0.3;
        let start = cell_of(at[0], at[1], n);
        let land = spread(start, n, near).len();
        let mut seen = vec![false; walk.v.len()];
        let (mut next, mut open) = (0, vec![start]);
        seen[start] = true;
        while next < open.len() {
            let k = open[next];
            next += 1;
            for q in around(k, n) {
                if !seen[q] && near(q) && (walk.v[q] - walk.v[k]).abs() < CLIMB * cell {
                    seen[q] = true;
                    open.push(q);
                }
            }
        }
        open.len() as f32 / land as f32
    }
}

/// Changes the ground by `f(x, z, y)` within `reach` of a place; returns what was there.
fn mould(h: &mut Grid, at: [f32; 2], reach: f32, f: impl Fn(f32, f32, f32) -> f32) -> Vec<(usize, f32)> {
    let cell = h.cell();
    let r = (reach / cell).ceil() as i32;
    let mut old = Vec::new();
    for dj in -r..=r {
        for di in -r..=r {
            let (x, z) = (at[0] + di as f32 * cell, at[1] + dj as f32 * cell);
            if z.abs() < 0.5 * DEPTH - cell {
                let k = cell_of(x, z, h.n);
                // The place of the sample itself, on the side of the seam where `at` is.
                let (sx, sz) = (at[0] + gap(at[0], to_x(k % h.n, cell)), to_z(k / h.n, cell));
                old.push((k, h.v[k]));
                h.v[k] = f(sx, sz, h.v[k]);
            }
        }
    }
    old
}

/// Levels a disc at its own height, with a soft rim.
fn level(h: &mut Grid, at: [f32; 2], flat: f32, soft: f32) -> Vec<(usize, f32)> {
    let ring: Vec<f32> = disc(at, flat).map(|p| h.sample(p[0], p[1])).collect();
    let y = (ring.iter().sum::<f32>() / ring.len() as f32).max(3.0);
    mould(h, at, soft, |x, z, old| {
        let w = 1.0 - smoothstep(flat, soft, (x - at[0]).hypot(z - at[1]));
        old + (y - old) * w
    })
}

/// Points spread over a disc.
fn disc(at: [f32; 2], radius: f32) -> impl Iterator<Item = [f32; 2]> {
    (0..33).map(move |k| {
        let (s, c) = (k as f32 * 2.4).sin_cos();
        let r = radius * (k as f32 / 32.0).sqrt();
        [at[0] + c * r, at[1] + s * r]
    })
}

/// Highest less lowest ground over a disc.
fn relief(h: &Grid, at: [f32; 2], radius: f32) -> f32 {
    let (low, high) = disc(at, radius).map(|p| h.sample(p[0], p[1])).fold((f32::MAX, f32::MIN), |(a, b), y| (a.min(y), b.max(y)));
    high - low
}

const BEARINGS: usize = 16;

fn bearing(k: usize) -> [f32; 2] {
    let a = k as f32 * TAU / BEARINGS as f32;
    [a.cos(), a.sin()]
}

/// How well a landmark of some height shows from a boat `SEEN` meters off that way, from 0 to 1:
/// the share of it over the woods before it, and most of all the share against the sky.
fn shows(small: &Grid, sea: &[bool], foot: [f32; 2], tall: f32, way: [f32; 2]) -> f32 {
    let eye = [foot[0] + SEEN * way[0], foot[1] + SEEN * way[1]];
    if eye[1].abs() > 0.5 * DEPTH - 40.0 || !sea[cell_of(eye[0], eye[1], small.n)] || pack(eye[0], eye[1]) > 0.02 {
        return 0.0;
    }
    // Heights as slopes over the eye, less the fall of the horizon.
    let slope = |y: f32, d: f32| (y - 2.0) / d - 0.5 * d / CURVE;
    let highest = |from: f32, to: f32| {
        let steps = ((to - from) / 32.0) as usize;
        (0..=steps).fold(f32::MIN, |top, k| {
            let d = from + k as f32 * 32.0;
            let z = eye[1] - way[1] * d;
            if z.abs() > 0.5 * DEPTH - 40.0 {
                return top;
            }
            let y = small.sample(eye[0] - way[0] * d, z);
            top.max(slope(if y > 1.0 { y + WOODS } else { 0.0 }, d))
        })
    };
    let ground = small.sample(foot[0], foot[1]);
    let (low, high) = (slope(ground, SEEN), slope(ground + tall, SEEN));
    let over = |s: f32| ((high - s.max(low)) / (high - low)).max(0.0);
    let before = highest(64.0, SEEN - 70.0);
    let behind = highest(SEEN + 70.0, SEEN + 3200.0);
    0.3 * over(before) + 0.7 * over(before.max(behind))
}

/// The sum over all bearings of how well a landmark shows, and the bearing at whose sides it shows best.
fn views(small: &Grid, sea: &[bool], foot: [f32; 2], tall: f32) -> (f32, [f32; 2]) {
    let each: Vec<f32> = (0..BEARINGS).map(|k| shows(small, sea, foot, tall, bearing(k))).collect();
    let beside = |k: usize| each[k] + 0.4 * (each[(k + 1) % BEARINGS] + each[(k + BEARINGS - 1) % BEARINGS]);
    let best = (0..BEARINGS).max_by(|a, b| beside(*a).total_cmp(&beside(*b))).unwrap_or(0);
    (each.iter().sum(), bearing(best))
}

/// Height of the landmark of a form over its foot.
fn tall(form: &str) -> f32 {
    if form == "crater" { RIM } else { Form::named(form).map_or(0.0, Form::tall) }
}

/// Way from the middle of the level ground to the middle of the landmark behind it.
const BEHIND: f32 = 78.0;

struct Search<'a> {
    small: Grid,
    sea: Vec<bool>,
    /// Cells of 32 m that a stream crosses.
    wet: Vec<bool>,
    ways: Ways,
    h: &'a mut Grid,
}

/// Chooses the sites and prepares their ground. An island without a fit place has none.
pub fn choose(h: &mut Grid, water: &Water, seed: u32) -> Vec<Site> {
    let small = h.reduced(h.n / 1024);
    let mut wet = vec![false; small.v.len()];
    water.streams.iter().flat_map(|s| &s.points).for_each(|p| wet[cell_of(p[0], p[2], small.n)] = true);
    let mut search = Search { sea: ocean(&small), small, wet, ways: Ways::new(h), h };
    MAINS.iter().filter_map(|m| if m.form == "cave" { search.cave(m) } else { search.stand(m, seed) }).collect()
}

/// The largest piece of land about the middle of a main island, on cells of 32 m.
pub(crate) fn island(small: &Grid, m: &Main) -> Vec<usize> {
    let (n, cell) = (small.n, small.cell());
    let mut done = vec![false; small.v.len()];
    let mut best = Vec::new();
    for k in 0..small.v.len() {
        let (x, z) = (to_x(k % n, cell), to_z(k / n, cell));
        let near = gap(m.at[0], x).abs() < m.half[0] && (z - m.at[1]).abs() < m.half[1];
        if near && !done[k] && small.v[k] > 0.0 {
            let land = spread(k, n, |q| small.v[q] > 0.0);
            land.iter().for_each(|q| done[*q] = true);
            if land.len() > best.len() {
                best = land;
            }
        }
    }
    // Where two islands have grown together, only what lies near this one is its own.
    best.retain(|k| {
        gap(m.at[0], to_x(k % n, cell)).abs() < 1.9 * m.half[0] && (to_z(k / n, cell) - m.at[1]).abs() < 2.0 * m.half[1]
    });
    best
}

impl Search<'_> {
    fn dry(&self, x: f32, z: f32, reach: f32) -> bool {
        disc([x, z], reach).all(|p| !self.wet[cell_of(p[0], p[1], self.small.n)])
    }

    fn site(&self, m: &Main, at: [f32; 2], toward: [f32; 2], mark: [f32; 2], ways: &Ways) -> Option<Site> {
        let (beach, _) = ways.to(at[0], at[1])?;
        let on = |p: [f32; 2]| [wrap(p[0]), self.h.sample_cubic(p[0], p[1]), p[1]];
        Some(Site {
            id: m.id.to_owned(),
            form: m.form.to_owned(),
            climate: m.climate.to_owned(),
            place: on(at),
            toward,
            beach: on(beach),
            mark: on(mark),
            tall: tall(m.form),
        })
    }

    /// Keeps the ground as moulded if one can still walk to the place, or puts it back.
    fn settle(&mut self, m: &Main, at: [f32; 2], toward: [f32; 2], mark: [f32; 2], old: Vec<(usize, f32)>) -> Option<Site> {
        let ways = Ways::new(self.h);
        // The first beach may lie on any side of the hill of the cave.
        let joined = m.form != "cave" || Ways::share(self.h, at, 2500.0) > 0.7;
        let site = self.site(m, at, toward, mark, &ways).filter(|_| joined);
        if site.is_some() {
            self.ways = ways;
        } else {
            old.into_iter().rev().for_each(|(k, y)| self.h.v[k] = y);
        }
        site
    }

    /// A place near the shore that boats see from many sides.
    fn stand(&mut self, m: &Main, seed: u32) -> Option<Site> {
        let crater = m.form == "crater";
        let (n, cell) = (self.small.n, self.small.cell());
        let mut found: Vec<(f32, [f32; 2], [f32; 2])> = Vec::new();
        for k in island(&self.small, m) {
            let at = [to_x(k % n, cell), to_z(k / n, cell)];
            let y = self.small.v[k];
            let Some((_, way)) = self.ways.to(at[0], at[1]) else { continue };
            if !(if crater { 10.0..140.0 } else { 5.0..130.0 }).contains(&y) || way > 2600.0 {
                continue;
            }
            let rough = relief(self.h, at, if crater { 90.0 } else { ROUND });
            if rough > if crater { 60.0 } else { 15.0 } || !self.dry(at[0], at[1], if crater { 130.0 } else { 45.0 }) {
                continue;
            }
            let (mut seen, toward) = views(&self.small, &self.sea, at, tall(m.form));
            if seen < 1.0 {
                continue;
            }
            if !crater {
                let foot = [at[0] - BEHIND * toward[0], at[1] - BEHIND * toward[1]];
                let ground = self.h.sample(foot[0], foot[1]);
                if !(3.0..160.0).contains(&ground) || ground < y - 8.0 || relief(self.h, foot, 34.0) > 24.0 || !self.dry(foot[0], foot[1], 45.0) {
                    continue;
                }
                seen = views(&self.small, &self.sea, foot, tall(m.form)).0;
                if shows(&self.small, &self.sea, foot, tall(m.form), toward) < 0.5 {
                    continue;
                }
            }
            // The ends of an island reach into other climates.
            let astray = ((at[1] - m.at[1]).abs() / m.half[1] - 0.7).max(0.0);
            let worth = -8.0 * astray + 1.5 * seen - rough * if crater { 0.06 } else { 0.2 } - way / 900.0;
            found.push((worth, at, toward));
        }
        found.sort_by(|a, b| b.0.total_cmp(&a.0));
        for (_, at, toward) in found.into_iter().take(40) {
            let mut old = level(self.h, at, ROUND, if crater { 44.0 } else { 64.0 });
            let mark = if crater {
                old.extend(self.raise(at, toward, seed));
                at
            } else {
                let foot = [at[0] - BEHIND * toward[0], at[1] - BEHIND * toward[1]];
                // Where the discs meet, the level ground keeps its height.
                let own = disc(foot, 20.0).map(|p| self.h.sample(p[0], p[1])).sum::<f32>() / 33.0;
                old.extend(mould(self.h, foot, 62.0, |x, z, y| {
                    let w = (1.0 - smoothstep(26.0, 62.0, (x - foot[0]).hypot(z - foot[1]))) * smoothstep(ROUND, ROUND + 8.0, (x - at[0]).hypot(z - at[1]));
                    y + (own - y) * w
                }));
                foot
            };
            if let Some(site) = self.settle(m, at, toward, mark, old) {
                return Some(site);
            }
        }
        None
    }

    /// A cone about a level floor, breached on the side it looks to.
    fn raise(&mut self, at: [f32; 2], toward: [f32; 2], seed: u32) -> Vec<(usize, f32)> {
        let floor = self.h.sample(at[0], at[1]);
        mould(self.h, at, 250.0, |x, z, old| {
            let (dx, dz) = (x - at[0], z - at[1]);
            let r = dx.hypot(dz).max(0.1);
            let facing = (dx * toward[0] + dz * toward[1]) / r;
            let wall = 1.0 - smoothstep(0.62, 0.9, facing);
            let ragged = 1.0 + 0.5 * fbm(x, z, 60.0, 3, seed ^ 61);
            let crest = RIM * wall * ragged * (0.8 - 0.2 * facing);
            let shape = if r < CREST { crest * smoothstep(ROUND + 1.0, CREST, r) } else { crest - 0.58 * (r - CREST) };
            old.max(floor + shape)
        })
    }

    /// A foot of the slope of the highest hill, with room inside for a hall 30 m wide.
    fn cave(&mut self, m: &Main) -> Option<Site> {
        let (n, cell) = (self.small.n, self.small.cell());
        let land = island(&self.small, m);
        let high = land.iter().copied().max_by(|a, b| self.small.v[*a].total_cmp(&self.small.v[*b]))?;
        let middle = [to_x(high % n, cell), to_z(high / n, cell)];
        let summit = (0..1600)
            .map(|k| [middle[0] + (k % 40) as f32 * 4.0 - 78.0, middle[1] + (k / 40) as f32 * 4.0 - 78.0])
            .max_by(|a, b| self.h.sample(a[0], a[1]).total_cmp(&self.h.sample(b[0], b[1])))?;
        let mut found: Vec<(f32, [f32; 2], [f32; 2])> = Vec::new();
        for k in 0..14_400 {
            let at = [summit[0] + (k % 120) as f32 * 12.0 - 714.0, summit[1] + (k / 120) as f32 * 12.0 - 714.0];
            let far = (at[0] - summit[0]).hypot(at[1] - summit[1]);
            if far > 720.0 || self.ways.to(at[0], at[1]).is_none() || !self.dry(at[0], at[1], 40.0) {
                continue;
            }
            for a in (0..16).map(|a| a as f32 * TAU / 16.0) {
                let toward = [a.cos(), a.sin()];
                // The hill must stand behind, or the light would not be over the cave.
                if (at[0] - summit[0]) * toward[0] + (at[1] - summit[1]) * toward[1] < 0.5 * far {
                    continue;
                }
                let Some(cover) = room(self.h, at, toward) else { continue };
                let out = |d: f32| self.h.sample(at[0] + d * toward[0], at[1] + d * toward[1]);
                let here = out(0.0);
                let approach = [12.0, 24.0, 36.0].iter().map(|d| (out(*d) - here).abs() / d).sum::<f32>() / 3.0;
                if here < 8.0 || approach > 0.5 {
                    continue;
                }
                found.push(((cover - 13.0).min(8.0) * 0.1 - 6.0 * approach - far / 400.0, at, toward));
            }
        }
        found.sort_by(|a, b| b.0.total_cmp(&a.0));
        for (_, at, toward) in found.into_iter().take(60) {
            let apron = [at[0] + 13.0 * toward[0], at[1] + 13.0 * toward[1]];
            let y = self.h.sample(at[0], at[1]);
            let old = mould(self.h, apron, 46.0, |x, z, ground| {
                let out = (x - at[0]) * toward[0] + (z - at[1]) * toward[1];
                // The slope behind the threshold stays whole.
                let w = (1.0 - smoothstep(15.0, 46.0, (x - apron[0]).hypot(z - apron[1]))) * smoothstep(-5.0, 0.0, out);
                ground + (y - ground) * w
            });
            if room(self.h, at, toward).is_none() {
                old.into_iter().for_each(|(k, y)| self.h.v[k] = y);
            } else if let Some(site) = self.settle(m, at, toward, summit, old) {
                return Some(site);
            }
        }
        None
    }
}

/// Ground over the floor of a hall behind an entrance, in meters, if there is enough of it: over a
/// disc of 38 m whose middle lies 50 m in, and over the passage to it.
#[must_use]
pub fn room(h: &Grid, at: [f32; 2], toward: [f32; 2]) -> Option<f32> {
    let y = h.sample(at[0], at[1]);
    let within = |d: f32| [at[0] - d * toward[0], at[1] - d * toward[1]];
    let over = |p: [f32; 2]| h.sample(p[0], p[1]) - y;
    let least = disc(within(50.0), 19.0).map(over).fold(f32::MAX, f32::min);
    (least > 14.0 && over(within(12.0)) > 4.5 && over(within(22.0)) > 8.0).then_some(least)
}

impl Site {
    /// Meters of open ground that a place needs about it.
    fn bare(&self, x: f32, z: f32) -> bool {
        let far = |p: [f32; 2]| gap(p[0], x).hypot(z - p[1]);
        if self.form == "cave" {
            let apron = [self.place[0] + 15.0 * self.toward[0], self.place[2] + 15.0 * self.toward[1]];
            return far(apron) < 21.0;
        }
        far([self.place[0], self.place[2]]) < ROUND || (self.form != "crater" && far([self.mark[0], self.mark[2]]) < 40.0)
    }
}

/// Takes the trees off the sites and lets the light in.
pub fn clear(sites: &[Site], trees: &mut Vec<TreeInfo>, light: &mut [f32]) {
    trees.retain(|t| {
        let (x, z) = (t.x as f32 - 0.5 * WIDTH, t.y as f32 - 0.5 * DEPTH);
        !sites.iter().any(|s| s.bare(x, z))
    });
    let n = (light.len() * 2).isqrt();
    let cell = WIDTH / n as f32;
    for s in sites {
        for d in 0..400 {
            let (x, z) = (s.place[0] + (d % 20) as f32 * cell - 9.5 * cell, s.place[2] + (d / 20) as f32 * cell - 9.5 * cell);
            if s.bare(x, z) {
                light[cell_of(x, z, n)] = 1.0;
            }
        }
    }
}
