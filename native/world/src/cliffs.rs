//! Limestone cliffs on the first island, on the shore that faces the swell: a bench of level beds
//! is raised along it, a few valleys lead down to the water, and the sea cuts coves, stacks and
//! caves into it (`arbrume-geology`).
//!
//! The distances and weights are chosen by eye.
use arbrume_geology::{Coast, Map, Region, RegionError, Rock, signed_distance};
use glam::Vec2;

use crate::grid::{DEPTH, Grid, WIDTH, cell_of, fbm, gap, smoothstep, to_x, to_z};
use crate::islands::{MAINS, Main};
use crate::sites::{Ways, island};
use crate::water::Water;

/// The region of Arbrume whose rock and waves these are.
const REGION: &str = "algarve_like";
/// Turns the seed of the world into that of the rock: among twelve tried, this one leaves the most
/// stacks, caves and sand in world 21, the one that the game comes with.
const ROCK: u32 = 23;
/// Ground about the highest summit from which one must be able to walk to the shore, in meters,
/// and the columns of the map of such ways.
const HILL: f32 = 250.0;
const WALK: usize = 4096;
/// Half the length of the coast that is cut, and how far it goes inland and out to sea.
const LONG: f32 = 1000.0;
const INLAND: f32 = 420.0;
const SEAWARD: f32 = 620.0;
/// Cells on which the sea works, in meters.
const CELL: f32 = 0.5;
/// Cells of the map of the share of the change.
const SHARE_CELL: f32 = 4.0;
/// How far the bench stands out before the old shore, and where it has died out inland.
const OUT: f32 = 85.0;
const BACK: [f32; 2] = [150.0, 330.0];
/// Valleys, where the bench is left out: how many, the way between two, half the width of the
/// floor, its height at the shore, and the slope of the sides.
const VALLEYS: usize = 4;
const APART: f32 = 330.0;
const FLOOR: f32 = 9.0;
const MOUTH: f32 = 2.4;
const SIDES: f32 = 0.6;
/// Share of its strength that the rock has at the mouth of a valley, and how far that goes.
const WEAK: f32 = 0.4;
const BAY: [f32; 2] = [35.0, 120.0];

/// A valley down to the shore: where it meets it, and the way inland.
#[derive(Debug, Clone, Copy)]
struct Valley {
    mouth: Vec2,
    inland: Vec2,
}

/// The coast that is to be cut.
pub struct Shore {
    rock: Rock,
    /// Middle of it; places below are relative to this one, so that they may cross the seam.
    pub middle: [f32; 2],
    /// The way to the open sea.
    out: Vec2,
    valleys: Vec<Valley>,
    /// Distance to the old shore, positive inland.
    old: Map,
    seed: u32,
}

/// The coast that the sea has cut.
pub struct Cliffs {
    /// Middle of the coast; the places of `coast` are relative to it.
    pub middle: [f32; 2],
    pub rock: Rock,
    pub coast: Coast,
    /// Share of the change at a place: 1 along the coast, 0 where the old land remains.
    pub share: Map,
    /// Sand in the cove of a valley, where one can land and walk inland.
    pub start: Option<[f32; 3]>,
}

fn place(small: &Grid, k: usize) -> [f32; 2] {
    [to_x(k % small.n, small.cell()), to_z(k / small.n, small.cell())]
}

/// How well each place on the shore of an island suits: open to the swell that comes from `out`,
/// with hills that do not rise at once.
fn suited(h: &Grid, small: &Grid, m: &Main, out: Vec2) -> Vec<([f32; 2], f32)> {
    let side = Vec2::new(-out.y, out.x);
    let at = |p: [f32; 2], d: Vec2| small.sample(p[0] + d.x, p[1] + d.y);
    // The cave is made in the highest hill of the island.
    let land = island(small, m);
    let Some(top) = land.iter().copied().max_by(|a, b| small.v[*a].total_cmp(&small.v[*b])) else { return Vec::new() };
    let walked = Ways::walked(h, place(small, top), HILL);
    land.into_iter()
        .map(|k| place(small, k))
        .filter(|p| walked[cell_of(p[0], p[1], WALK)])
        .filter(|p| at(*p, 40.0 * out) < 0.0)
        .map(|p| {
            let free = (0..5).filter(|a| {
                let way = (out + (*a as f32 - 2.0) * 0.45 * side).normalize();
                (2..45).all(|d| at(p, d as f32 * 40.0 * way) < 0.0)
            });
            let hill = at(p, -180.0 * out);
            let gentle = smoothstep(2.0, 12.0, hill) * (1.0 - smoothstep(45.0, 110.0, hill));
            (p, free.count() as f32 / 5.0 * (0.15 + gentle))
        })
        .collect()
}

impl Shore {
    /// Chooses the coast on the first island, or none where no shore meets the swell.
    ///
    /// # Errors
    /// When the region of Arbrume cannot be read.
    pub fn choose(h: &Grid, seed: u32) -> Result<Option<Self>, RegionError> {
        let rock = Rock::new(&Region::named(REGION)?, u64::from(seed ^ ROCK))?;
        let from = rock.region().coast.swell_from.to_radians();
        let out = Vec2::new(from.sin(), -from.cos());
        let small = h.reduced(h.n / 1024);
        let shore = suited(h, &small, &MAINS[0], out);
        let about = |p: [f32; 2]| {
            let worth = |q: &([f32; 2], f32)| q.1 * (1.0 - smoothstep(0.3 * LONG, 0.9 * LONG, gap(p[0], q.0[0]).hypot(q.0[1] - p[1])));
            shore.iter().map(worth).sum::<f32>()
        };
        let best = shore.iter().map(|p| (p.0, about(p.0))).max_by(|a, b| a.1.total_cmp(&b.1));
        let Some((middle, _)) = best.filter(|b| b.1 > 0.0) else { return Ok(None) };
        let half = Vec2::new(out.y.abs() * LONG + out.x.abs() * SEAWARD, out.x.abs() * LONG + out.y.abs() * SEAWARD);
        let size = [half.x, half.y].map(|v| (2.0 * v / CELL) as usize);
        let land = Map::from_fn(size, CELL, -half, |at| h.sample_cubic(middle[0] + at.x, middle[1] + at.y) > 0.0);
        let mut new = Self { rock, middle, out, valleys: Vec::new(), old: signed_distance(&land), seed };
        new.valleys = new.find_valleys(h);
        Ok(Some(new))
    }

    /// The rock that it is cut in; its places are relative to `middle`.
    #[must_use]
    pub fn rock(&self) -> &Rock {
        &self.rock
    }

    /// Share of the change at a place: 1 along the coast, 0 at its ends and in the hills.
    fn share(&self, at: Vec2) -> f32 {
        let (along, out) = (at.dot(Vec2::new(-self.out.y, self.out.x)), at.dot(self.out));
        (1.0 - smoothstep(0.62 * LONG, 0.9 * LONG, along.abs()))
            * smoothstep(-INLAND, -INLAND + 120.0, out)
            * (1.0 - smoothstep(SEAWARD - 200.0, SEAWARD - 60.0, out))
    }

    /// How far the bench stands out before the old shore.
    fn reach(&self, at: Vec2) -> f32 {
        let uneven = 1.0 + 0.9 * fbm(at.x + self.middle[0], at.y + self.middle[1], 420.0, 3, self.seed ^ 0xC11F);
        OUT * self.share(at) * uneven.clamp(0.4, 1.6)
    }

    /// Places on the old shore where the land behind is lowest, each with its way inland.
    fn find_valleys(&self, h: &Grid) -> Vec<Valley> {
        let side = Vec2::new(-self.out.y, self.out.x);
        let mut found: Vec<(f32, Valley)> = Vec::new();
        for k in 0..120 {
            let along = (k as f32 / 119.0 - 0.5) * 1.1 * LONG;
            // From the sea to the first shore on this line.
            let line = (0..260).map(|d| side * along + self.out * (SEAWARD - 60.0 - 4.0 * d as f32));
            let Some(mouth) = line.into_iter().find(|p| self.old.at(*p) > 0.0) else { continue };
            let slope = |d: Vec2| self.old.at(mouth + 60.0 * d) - self.old.at(mouth - 60.0 * d);
            let inland = (Vec2::new(slope(Vec2::X), slope(Vec2::Y)).normalize_or(-self.out) - 0.6 * self.out).normalize_or(-self.out);
            let hill = (1..=6).map(|d| {
                let p = mouth + 40.0 * d as f32 * inland;
                h.sample(self.middle[0] + p.x, self.middle[1] + p.y).max(0.0)
            });
            found.push((hill.sum::<f32>() / 6.0 + 0.02 * along.abs(), Valley { mouth, inland }));
        }
        found.sort_by(|a, b| a.0.total_cmp(&b.0));
        let mut out: Vec<Valley> = Vec::new();
        for (_, v) in found {
            if out.len() < VALLEYS && out.iter().all(|o| o.mouth.distance(v.mouth) > APART) {
                out.push(v);
            }
        }
        out
    }

    /// Height up to which the bench is raised by a valley.
    fn beside(&self, valley: &Valley, at: Vec2) -> f32 {
        let off = at - valley.mouth;
        let along = off.dot(valley.inland);
        let bend = 26.0 * fbm(at.x + self.middle[0], at.y + self.middle[1], 150.0, 2, self.seed ^ 0xC120) * smoothstep(0.0, 80.0, along);
        let across = (off.dot(Vec2::new(-valley.inland.y, valley.inland.x)) + bend).abs();
        // It widens to its mouth.
        let half = FLOOR + 0.12 * (60.0 - along).clamp(0.0, 120.0);
        MOUTH + SIDES * (across - half).max(0.0)
    }

    /// Raises the bench: before the rivers, so that they find their way over it.
    pub fn raise(&self, h: &mut Grid) {
        self.each(h, |at, y| {
            let (old, share) = (self.old.at(at), self.share(at));
            // The height map goes a little past the first shore of the bench, whose edge it blurs.
            if share <= 0.0 || old < -self.reach(at) - 12.0 {
                return y;
            }
            let bench = self.rock.land(at) * share * (1.0 - smoothstep(BACK[0], BACK[1], old));
            let bench = self.valleys.iter().map(|v| self.beside(v, at)).fold(bench, |y, v| -rounded(-y, -v));
            rounded(y, bench)
        });
    }

    /// Lets the sea cut the bench, and ends the streams at the new shore.
    ///
    /// # Errors
    /// When the sea would have to go farther than the cells of the map allow.
    pub fn cut(&self, h: &mut Grid, water: &mut Water) -> Result<Cliffs, RegionError> {
        let ground = self.old.map(|i, _| {
            let at = self.old.place(i);
            h.sample_cubic(self.middle[0] + at.x, self.middle[1] + at.y)
        });
        let coast = Coast::cut_into(&self.rock, ground, |at| {
            if self.old.at(at) < -self.reach(at) {
                return 0.0;
            }
            let mouth = self.valleys.iter().map(|v| v.mouth.distance(at)).fold(f32::MAX, f32::min);
            let weak = WEAK + (1.0 - WEAK) * smoothstep(BAY[0], BAY[1], mouth);
            weak / smoothstep(0.0, 0.5, self.share(at))
        })?;
        self.each(h, |at, y| {
            let share = smoothstep(0.0, 0.3, self.share(at));
            let first = -self.old.at(at) - self.reach(at);
            if share <= 0.0 {
                return y;
            }
            if coast.cliff.at(at) > 0.0 {
                return if share < 1.0 { y } else { coast.top(at) };
            }
            let bed = coast.floor.at(at).max(coast.sand.at(at));
            bed + (y - bed) * (1.0 - share * (1.0 - smoothstep(60.0, 260.0, first)))
        });
        for s in &mut water.streams {
            if let Some(end) = s.points.iter().position(|p| self.holds(p[0], p[2]) && h.sample(p[0], p[2]) < -0.3) {
                s.points.truncate(end + 1);
            }
        }
        water.streams.retain(|s| s.points.len() > 1);
        let start = self.start(h, &coast);
        let size = [0, 1].map(|k| (self.old.size[k] as f32 * CELL / SHARE_CELL) as usize);
        let share = Map::from_fn(size, SHARE_CELL, self.old.origin, |at| self.share(at));
        Ok(Cliffs { middle: self.middle, rock: self.rock.clone(), coast, share, start })
    }

    fn holds(&self, x: f32, z: f32) -> bool {
        self.share(Vec2::new(gap(self.middle[0], x), z - self.middle[1])) > 0.0
    }

    /// Sand by the mouth of the valley with most cliffs about it, with water for a boat close by.
    fn start(&self, h: &Grid, coast: &Coast) -> Option<[f32; 3]> {
        let on = |p: Vec2| h.sample_cubic(self.middle[0] + p.x, self.middle[1] + p.y);
        let ring = |p: Vec2, r: f32| (0..8).map(move |a| p + r * Vec2::from_angle(a as f32 * std::f32::consts::FRAC_PI_4));
        let walls = |v: &Valley| [60.0, 90.0, 120.0, 150.0].iter().map(|r| ring(v.mouth, *r).filter(|p| on(*p) > 14.0).count()).sum::<usize>();
        let mut valleys = self.valleys.clone();
        valleys.sort_by_key(|v| std::cmp::Reverse(walls(v)));
        valleys.iter().find_map(|v| {
            (0..9000)
                .map(|k| v.mouth + 1.6 * (k as f32).sqrt() * Vec2::from_angle(k as f32 * 2.4))
                .find(|p| {
                    (1.25..1.9).contains(&on(*p))
                        && coast.cliff.at(*p) < -6.0
                        && ring(*p, 4.0).all(|q| (on(q) - on(*p)).abs() < 0.7 && coast.sand.at(q) > coast.floor.at(q))
                        && ring(*p, 32.0).any(|q| on(q) < -1.0)
                })
                .map(|p| [self.middle[0] + p.x, on(p), self.middle[1] + p.y])
        })
    }

    /// Sets the height of every sample about the coast by `f(place, height)`.
    fn each(&self, h: &mut Grid, f: impl Fn(Vec2, f32) -> f32) {
        let (cell, half) = (h.cell(), -self.old.origin);
        let (wide, deep) = ((half.x / cell) as i32, (half.y / cell) as i32);
        for j in -deep..=deep {
            for i in -wide..=wide {
                let (x, z) = (self.middle[0] + i as f32 * cell, self.middle[1] + j as f32 * cell);
                if z.abs() < 0.5 * DEPTH - cell {
                    let k = cell_of(x, z, h.n);
                    let at = Vec2::new(gap(self.middle[0], to_x(k % h.n, cell)), to_z(k / h.n, cell) - self.middle[1]);
                    h.v[k] = f(at, h.v[k]);
                }
            }
        }
    }
}

/// The higher of two heights, rounded where they meet.
fn rounded(a: f32, b: f32) -> f32 {
    let t = (0.5 + (a - b) / 12.0).clamp(0.0, 1.0);
    b + (a - b) * t + 3.0 * t * (1.0 - t)
}

const _: () = assert!(LONG + SEAWARD < 0.25 * WIDTH);
