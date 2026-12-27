//! The cliffs as the game needs them, worked out once and kept in `cliffs.bin` (`docs/data.md`):
//! maps of the ground about them, the distance to their rock, and their surface.
//!
//! Places are relative to `middle`, the middle of the coast, so that they may cross the seam.
use std::io;

use arbrume_geology::{Cliffs as Solid, RegionError, Surface};
use bytemuck::{Pod, Zeroable};
use glam::{Vec2, Vec3};
use rayon::prelude::*;

use crate::cliffs::Cliffs;
use crate::grid::{Grid, gap, smoothstep};

/// How far from the edge of the cliffs, to either side, the rock takes the place of the height map.
pub const REACH: f32 = 12.0;
/// Where the rock begins to go over into the height map.
const BLEND: f32 = 8.0;
/// `rim` where there are no cliffs, and its steps, in meters.
const NONE: i8 = i8::MAX;
const RIM_STEP: f32 = 0.25;
/// Least share of the change of the coast (`Shore::share`) with cliffs, and that with whole ones.
const ENDS: [f32; 2] = [0.05, 0.3];
/// Cells of the distances, how many a brick has along each side, and the largest distance kept.
const CELL: f32 = 0.5;
const SIDE: usize = 16;
const EDGE: usize = SIDE + 1;
const BRICK: f32 = CELL * SIDE as f32;
const FAR: f32 = 2.0;
/// Heights between which there is rock: whole bricks, and whole tiles of the coarsest surface.
const LOW: f32 = -16.0;
const HIGH: f32 = 112.0;
/// A brick without distances: outside the cliffs, all air, all rock.
const OUTSIDE: u32 = u32::MAX;
const AIR: u32 = u32::MAX - 1;
const ROCK: u32 = u32::MAX - 2;
/// Cells of the surface at each level of detail, and the side of the pieces it comes in.
pub const LEVELS: [f32; 4] = [0.5, 1.0, 2.0, 4.0];
pub const PIECE: f32 = 128.0;
/// The level of the pieces that are the sand in the caves.
pub const SAND: u32 = 99;
/// Height that a walker steps up, in meters.
const STEP: f32 = 0.5;
const MAGIC: [u32; 2] = [0x4741_5243, 1];

/// A corner of the surface.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Pod, Zeroable)]
#[repr(C)]
pub struct Vertex {
    /// Place from the corner of its piece, in 1/256 m.
    pub at: [i16; 3],
    /// Height in the stack of beds, in centimeters.
    pub stratum: i16,
    /// Normal in 1/127, then how much of the sky is seen from here, in 1/127.
    pub normal: [i8; 4],
    /// Colour, sRGB, then the share of soil.
    pub color: [u8; 4],
    /// Share of the red sand of a sinkhole.
    pub fill: u32,
}

/// Parts of a meter in `Vertex::at`.
pub const PARTS: f32 = 256.0;

/// A square of the surface at one level of detail.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Piece {
    /// Its corner, in meters from `middle`: x, z.
    pub corner: [i32; 2],
    /// Index in `LEVELS`, or `SAND`.
    pub level: u32,
    pub vertices: Vec<Vertex>,
    pub triangles: Vec<u32>,
}

/// The cliffs, ready for the game.
#[derive(Debug, Clone, PartialEq)]
pub struct Crags {
    pub middle: [f32; 2],
    /// Place of the first sample of the maps, one per meter, and how many there are.
    pub low: [f32; 2],
    pub size: [usize; 2],
    /// Height of the sand and the bed of the sea, also in caves; elsewhere that of the land. In
    /// centimeters, as `top`, what one sees from above.
    pub floor: Vec<i16>,
    pub top: Vec<i16>,
    /// Distance to the edge of the cliffs, positive in the rock, in `RIM_STEP`.
    pub rim: Vec<i8>,
    /// Share of the sky that is seen from the floor.
    pub light: Vec<u8>,
    bricks: Vec<u32>,
    distances: Vec<[i8; EDGE * EDGE * EDGE]>,
    pub pieces: Vec<Piece>,
}

/// Count of bricks along x, y and z over maps of `size`.
fn bricks_of(size: [usize; 2]) -> [usize; 3] {
    let along = |n: usize| (n - 1) / BRICK as usize;
    [along(size[0]), ((HIGH - LOW) / BRICK) as usize, along(size[1])]
}

fn centimeters(v: f32) -> i16 {
    (v * 100.0).round().clamp(-32000.0, 32000.0) as i16
}

/// What the baking needs to know of every place, one per meter.
struct Plan<'a> {
    solid: Solid,
    share: &'a arbrume_geology::Map,
    heights: &'a Grid,
    middle: [f32; 2],
    low: Vec2,
    size: [usize; 2],
    /// How much higher the rock is put, so that it goes over into the height map.
    lift: Vec<f32>,
}

impl Plan<'_> {
    fn place(&self, k: usize) -> Vec2 {
        self.low + Vec2::new((k % self.size[0]) as f32, (k / self.size[0]) as f32)
    }

    fn each<T: Send>(&self, f: impl Fn(Vec2) -> T + Sync) -> Vec<T> {
        (0..self.size[0] * self.size[1]).into_par_iter().map(|k| f(self.place(k))).collect()
    }

    fn land(&self, at: Vec2) -> f32 {
        self.heights.sample_cubic(self.middle[0] + at.x, self.middle[1] + at.y)
    }

    fn is_coast(&self, at: Vec2) -> bool {
        self.share.at(at) > ENDS[0]
    }

    /// Whether the sea has cut a place under a roof.
    fn hollow(&self, at: Vec2) -> bool {
        let coast = self.solid.coast();
        coast.cliff.at(at) > 0.0 && coast.water.at(at) > -4.0
    }

    /// Whether the rock is drawn about a place.
    fn wanted(&self, at: Vec2) -> bool {
        self.is_coast(at) && (self.solid.coast().cliff.at(at).abs() < REACH + 1.5 || self.hollow(at))
    }

    /// Highest rock over a place.
    fn summit(&self, at: Vec2) -> f32 {
        let from = self.solid.coast().ground.at(at).max(0.0) + 8.0;
        let heights: Vec<f32> = (0..((from - LOW) / CELL) as usize).map(|k| from - k as f32 * CELL).collect();
        let found = self.solid.distances(at, &heights);
        let Some(k) = found.iter().position(|d| *d < 0.0) else { return LOW };
        if k == 0 { from } else { heights[k] + CELL * found[k] / (found[k] - found[k - 1]) }
    }

    fn lift_at(&self, at: Vec2) -> f32 {
        let rim = self.solid.coast().cliff.at(at);
        let ends = 1.0 - smoothstep(ENDS[0], ENDS[1], self.share.at(at));
        let share = smoothstep(BLEND, REACH, rim).max(ends * smoothstep(0.0, 4.0, rim));
        if share <= 0.0 || !self.wanted(at) {
            return 0.0;
        }
        share * (self.land(at) - self.summit(at)).clamp(-6.0, 6.0)
    }

    fn floor(&self, at: Vec2) -> f32 {
        let coast = self.solid.coast();
        let (land, rim) = (self.land(at), coast.cliff.at(at));
        if !self.is_coast(at) || rim < -REACH || (rim > BLEND && !self.hollow(at)) {
            return land;
        }
        // The rock itself shows where no sand lies on it.
        let bed = coast.sand.at(at).max(coast.floor.at(at) - 0.7);
        let whole = smoothstep(-REACH, -BLEND, rim) * smoothstep(ENDS[0], ENDS[1], self.share.at(at));
        land + (bed - land) * whole
    }

    fn rim(&self, at: Vec2) -> i8 {
        if self.is_coast(at) { (self.solid.coast().cliff.at(at) / RIM_STEP).round().clamp(-126.0, 126.0) as i8 } else { NONE }
    }
}

/// Between the four samples about a place.
fn between(size: [usize; 2], at: Vec2, v: impl Fn(usize) -> f32) -> f32 {
    let at = at.clamp(Vec2::ZERO, Vec2::new(size[0] as f32, size[1] as f32) - 1.001);
    let (k, t) = (at.y as usize * size[0] + at.x as usize, at.fract());
    let row = |k: usize| v(k) + (v(k + 1) - v(k)) * t.x;
    row(k) + (row(k + size[0]) - row(k)) * t.y
}

impl Crags {
    /// Works the cliffs out for the game, over the finished heights of the world.
    ///
    /// # Errors
    /// When a colour of the rock cannot be read.
    pub fn new(cliffs: &Cliffs, heights: &Grid) -> Result<Self, RegionError> {
        let solid = Solid::new(cliffs.rock.clone(), cliffs.coast.clone())?;
        let map = &cliffs.coast.cliff;
        let low = (map.origin / BRICK).ceil() * BRICK;
        let size = [0, 1].map(|k| ((map.size[k] as f32 * map.cell - (low - map.origin)[k]) / BRICK) as usize * BRICK as usize + 1);
        let mut plan = Plan { solid, share: &cliffs.share, heights, middle: cliffs.middle, low, size, lift: Vec::new() };
        plan.lift = plan.each(|at| plan.lift_at(at));
        let mut out = Self {
            middle: cliffs.middle,
            low: low.to_array(),
            size,
            floor: plan.each(|at| centimeters(plan.floor(at))),
            top: plan.each(|at| centimeters(plan.land(at))),
            rim: plan.each(|at| plan.rim(at)),
            light: Vec::new(),
            bricks: Vec::new(),
            distances: Vec::new(),
            pieces: Vec::new(),
        };
        out.fill(&plan);
        let wanted = plan.each(|at| plan.wanted(at));
        let top = |at: Vec2| out.surface(at, HIGH - 1.0).max(out.map(&out.floor, at));
        out.top = (wanted.par_iter().enumerate()).map(|(k, w)| if *w { centimeters(top(plan.place(k))) } else { out.top[k] }).collect();
        let light = |at: Vec2| (255.0 * out.sky(Vec3::new(at.x, out.map(&out.floor, at) + 0.3, at.y), Vec3::Y)) as u8;
        out.light = wanted.par_iter().enumerate().map(|(k, w)| if *w { light(plan.place(k)) } else { u8::MAX }).collect();
        for level in 0..LEVELS.len() {
            let pieces = out.pieces_of(&plan, level);
            out.pieces.extend(pieces);
        }
        let sand = out.cave_sand(&plan);
        out.pieces.extend(sand);
        Ok(out)
    }

    /// Works out the distances of every brick about the cliffs.
    fn fill(&mut self, plan: &Plan) {
        let [nx, ny, nz] = bricks_of(self.size);
        let heights: Vec<f32> = (0..=ny * SIDE).map(|k| LOW + k as f32 * CELL).collect();
        let stacks: Vec<Vec<Option<[i8; EDGE * EDGE * EDGE]>>> = (0..nx * nz)
            .into_par_iter()
            .map(|b| {
                let corner = plan.low + Vec2::new((b % nx) as f32, (b / nx) as f32) * BRICK;
                let on = |n: usize, cell: f32| corner + Vec2::new((n % EDGE) as f32, (n / EDGE) as f32) * cell;
                if !(0..EDGE * EDGE).any(|n| plan.wanted(on(n, CELL))) {
                    return Vec::new();
                }
                let columns: Vec<Vec<f32>> = (0..EDGE * EDGE)
                    .map(|n| {
                        let at = on(n, CELL);
                        let lift = between(plan.size, at - plan.low, |k| plan.lift[k]);
                        plan.solid.distances(at, &heights.iter().map(|y| y - lift).collect::<Vec<_>>())
                    })
                    .collect();
                let one = |brick: usize| {
                    std::array::from_fn(|k| {
                        let d = columns[k % (EDGE * EDGE)][brick * SIDE + k / (EDGE * EDGE)];
                        (d / FAR * 127.0).clamp(-127.0, 127.0) as i8
                    })
                };
                (0..ny).map(|brick| Some(one(brick))).collect()
            })
            .collect();
        self.bricks = vec![OUTSIDE; nx * ny * nz];
        for (b, stack) in stacks.into_iter().enumerate() {
            for (y, brick) in stack.into_iter().enumerate() {
                let Some(brick) = brick else { continue };
                self.bricks[b * ny + y] = if brick.iter().all(|d| *d == 127) {
                    AIR
                } else if brick.iter().all(|d| *d == -127) {
                    ROCK
                } else {
                    self.distances.push(brick);
                    self.distances.len() as u32 - 1
                };
            }
        }
    }

    fn map(&self, map: &[i16], at: Vec2) -> f32 {
        between(self.size, at - Vec2::from_array(self.low), |k| f32::from(map[k])) * 0.01
    }

    /// Distance to the rock, negative inside and no more than about 2 m near it.
    fn rock(&self, p: Vec3) -> f32 {
        let [nx, ny, nz] = bricks_of(self.size);
        let at = (p - Vec3::new(self.low[0], LOW, self.low[1])) / BRICK;
        let over = || p.y - self.map(&self.top, Vec2::new(p.x, p.z));
        if at.min_element() < 0.0 || at.x >= nx as f32 || at.y >= ny as f32 || at.z >= nz as f32 {
            return over();
        }
        let brick = at.floor();
        let own = match self.bricks[(brick.z as usize * nx + brick.x as usize) * ny + brick.y as usize] {
            OUTSIDE => return over(),
            AIR => return FAR,
            ROCK => return -FAR,
            k => &self.distances[k as usize],
        };
        let within = ((at - brick) * SIDE as f32).min(Vec3::splat(SIDE as f32 - 1e-3));
        let (i, t) = (within.floor(), within.fract());
        let first = (i.y as usize * EDGE + i.z as usize) * EDGE + i.x as usize;
        let line = |k: usize| f32::from(own[k]) + (f32::from(own[k + 1]) - f32::from(own[k])) * t.x;
        let sheet = |k: usize| line(k) + (line(k + EDGE) - line(k)) * t.z;
        (sheet(first) + (sheet(first + EDGE * EDGE) - sheet(first)) * t.y) * FAR / 127.0
    }

    /// First rock below a height, or a depth under everything.
    fn surface(&self, at: Vec2, from: f32) -> f32 {
        let mut y = from;
        while y > LOW {
            let d = self.rock(Vec3::new(at.x, y, at.y));
            if d < 0.005 {
                return y;
            }
            y -= (0.7 * d).max(0.02);
        }
        LOW
    }

    /// Share of the sky that a face at a place sees.
    fn sky(&self, p: Vec3, normal: Vec3) -> f32 {
        const RAYS: usize = 24;
        let (mut seen, mut all) = (0.0, 0.0);
        for k in 0..RAYS {
            let up = (k as f32 + 0.5) / RAYS as f32;
            let (s, c) = (k as f32 * 2.399_963).sin_cos();
            let way = Vec3::new(c * (1.0 - up * up).sqrt(), up, s * (1.0 - up * up).sqrt());
            let weight = 0.25 + way.dot(normal).max(0.0);
            all += weight;
            let mut far = 0.2;
            while far < 45.0 && p.y + far * way.y < HIGH {
                let d = self.rock(p + far * way);
                if d < 0.0 {
                    break;
                }
                far += d.max(0.25);
            }
            if far >= 45.0 || p.y + far * way.y >= HIGH {
                seen += weight;
            }
        }
        seen / all
    }

    /// The surface at one level of detail.
    fn pieces_of(&self, plan: &Plan, level: usize) -> Vec<Piece> {
        let cell = LEVELS[level];
        let side = 32.0 * cell.max(1.0);
        let end = plan.low + Vec2::new(plan.size[0] as f32, plan.size[1] as f32) - 1.0;
        let count = ((end - plan.low) / side).ceil();
        let tiles = (0..count.y as usize).flat_map(|j| (0..count.x as usize).map(move |i| Vec2::new(i as f32, j as f32)));
        let tiles: Vec<Vec2> = tiles.map(|t| plan.low + t * side).collect();
        let parts: Vec<Surface> = tiles
            .into_par_iter()
            .filter(|t| (0..=side as usize / 2).any(|j| (0..=side as usize / 2).any(|i| plan.wanted(*t + 2.0 * Vec2::new(i as f32, j as f32)))))
            .flat_map(|t| plan.solid.mesh(Vec3::new(t.x, LOW, t.y), Vec3::new(t.x + side, HIGH, t.y + side), cell))
            .collect();
        let whole = Surface::joined(&parts, 8.0);
        let coast = plan.solid.coast();
        let shown: Vec<bool> = (whole.points.par_iter())
            .map(|p| {
                let at = Vec2::new(p.x, p.z);
                let rim = coast.cliff.at(at);
                plan.is_coast(at) && rim > -REACH - cell && (rim < REACH + cell || (plan.hollow(at) && p.y < coast.top(at) - 1.5))
            })
            .collect();
        let vertices: Vec<(Vec3, Vertex)> = (0..whole.points.len())
            .into_par_iter()
            .map(|k| {
                let (p, n, skin) = (whole.points[k], whole.normals[k], whole.skins[k]);
                if !shown[k] {
                    return (p, Vertex::zeroed());
                }
                let at = Vec2::new(p.x, p.z);
                // Past the edge it goes under the ground of the height map.
                let sunk = 0.3 * smoothstep(REACH, REACH + 1.0, coast.cliff.at(at));
                let p = p + Vec3::Y * (between(plan.size, at - plan.low, |k| plan.lift[k]) - sunk);
                let sky = self.sky(p + 0.35 * n, n);
                let byte = |v: f32| (v * 255.0).round().clamp(0.0, 255.0) as u8;
                let [r, g, b] = skin.color.map(byte);
                (p, Vertex {
                    at: [0; 3],
                    stratum: centimeters(skin.stratum),
                    normal: [n.x, n.y, n.z, sky].map(|v| (v * 127.0).round() as i8),
                    color: [r, g, b, byte(skin.soil)],
                    fill: u32::from(byte(skin.fill)),
                })
            })
            .collect();
        let triangles = whole.triangles.chunks(3).filter(|t| t.iter().any(|k| shown[*k as usize]) && t.iter().all(|k| vertices[*k as usize].1 != Vertex::zeroed()));
        cut(plan.low, level as u32, &vertices, triangles.map(|t| [t[0], t[1], t[2]]))
    }

    /// The sand under the roofs, where the ground of the height map lies on top.
    fn cave_sand(&self, plan: &Plan) -> Vec<Piece> {
        let n = plan.size[0];
        let vertices: Vec<(Vec3, Vertex)> = (0..self.floor.len())
            .map(|k| {
                let at = plan.place(k);
                (Vec3::new(at.x, f32::from(self.floor[k]) * 0.01, at.y), Vertex { normal: [0, 127, 0, (self.light[k] / 2) as i8], ..Vertex::zeroed() })
            })
            .collect();
        let under = |k: usize| f32::from(self.rim[k]) * RIM_STEP > 4.0 && self.rim[k] != NONE && plan.hollow(plan.place(k));
        let quads = (0..self.floor.len() - n).filter(|k| k % n + 1 < n && [*k, k + 1, k + n, k + n + 1].into_iter().all(under));
        cut(plan.low, SAND, &vertices, quads.flat_map(|k| [[k, k + n, k + 1], [k + 1, k + n, k + n + 1]]).map(|t| t.map(|v| v as u32)))
    }
}

/// Cuts a surface into pieces, each with the corners of its own triangles.
fn cut(low: Vec2, level: u32, vertices: &[(Vec3, Vertex)], triangles: impl Iterator<Item = [u32; 3]>) -> Vec<Piece> {
    let mut by = std::collections::BTreeMap::<[i32; 2], Vec<[u32; 3]>>::new();
    for t in triangles {
        let middle = t.iter().map(|k| vertices[*k as usize].0).sum::<Vec3>() / 3.0;
        let corner = ((Vec2::new(middle.x, middle.z) - low) / PIECE).floor() * PIECE + low;
        by.entry([corner.x as i32, corner.y as i32]).or_default().push(t);
    }
    let piece = |(corner, triangles): ([i32; 2], Vec<[u32; 3]>)| {
        let mut own = std::collections::HashMap::<u32, u32>::new();
        let mut out = Piece { corner, level, vertices: Vec::new(), triangles: Vec::with_capacity(triangles.len() * 3) };
        // The corner is in the middle of the range of `i16`.
        let from = Vec3::new(corner[0] as f32 + 0.5 * PIECE, 0.0, corner[1] as f32 + 0.5 * PIECE);
        for k in triangles.into_iter().flatten() {
            let index = *own.entry(k).or_insert_with(|| {
                let (p, vertex) = vertices[k as usize];
                let at = ((p - from) * PARTS).round().clamp(Vec3::splat(-32767.0), Vec3::splat(32767.0));
                out.vertices.push(Vertex { at: [at.x as i16, at.y as i16, at.z as i16], ..vertex });
                out.vertices.len() as u32 - 1
            });
            out.triangles.push(index);
        }
        out
    };
    by.into_iter().collect::<Vec<_>>().into_par_iter().map(piece).collect()
}

/// The numbers of one part of the file, if it holds whole ones.
fn all<T: Pod>(bytes: Option<&[u8]>) -> Option<Vec<T>> {
    bytes.filter(|b| b.len() % size_of::<T>() == 0).map(bytemuck::pod_collect_to_vec)
}

/// What stands, falls, swims and floats asks; places are those of the world.
impl Crags {
    fn own(&self, [x, y, z]: [f32; 3]) -> Vec3 {
        Vec3::new(gap(self.middle[0], x), y, z - self.middle[1])
    }

    /// The nearest sample of the maps to a place, if they reach there.
    fn sample(&self, at: Vec2) -> Option<usize> {
        let p = (at - Vec2::from_array(self.low)).round();
        let inside = p.x >= 0.0 && p.y >= 0.0 && p.x < (self.size[0] - 1) as f32 && p.y < (self.size[1] - 1) as f32;
        inside.then(|| p.y as usize * self.size[0] + p.x as usize)
    }

    /// Distance to the edge of the cliffs, positive in the rock; none where there are no cliffs.
    #[must_use]
    pub fn rim(&self, x: f32, z: f32) -> Option<f32> {
        let p = self.own([x, 0.0, z]);
        let k = self.sample(Vec2::new(p.x, p.z)).filter(|k| self.rim[*k] != NONE)?;
        Some(f32::from(self.rim[k]) * RIM_STEP)
    }

    /// Whether the rock, not the height map, tells the ground of a place.
    #[must_use]
    pub fn covers(&self, x: f32, z: f32) -> bool {
        let p = self.own([x, 0.0, z]);
        let Some(k) = self.sample(Vec2::new(p.x, p.z)) else { return false };
        self.rim[k] != NONE && (f32::from(self.rim[k]).abs() * RIM_STEP < REACH || i32::from(self.top[k]) - i32::from(self.floor[k]) > 150)
    }

    /// Height of what one sees from above, where the rock tells it.
    #[must_use]
    pub fn height(&self, x: f32, z: f32) -> Option<f32> {
        self.covers(x, z).then(|| { let p = self.own([x, 0.0, z]); self.map(&self.top, Vec2::new(p.x, p.z)) })
    }

    /// Height of the sand or of the bed of the sea, also under a roof, where the rock is about.
    #[must_use]
    pub fn bed(&self, x: f32, z: f32) -> Option<f32> {
        self.covers(x, z).then(|| { let p = self.own([x, 0.0, z]); self.map(&self.floor, Vec2::new(p.x, p.z)) })
    }

    /// Distance to the rock or down to the sand, negative inside, at most about 2 m.
    #[must_use]
    pub fn clearance(&self, p: [f32; 3]) -> f32 {
        let p = self.own(p);
        self.rock(p).min(p.y - self.map(&self.floor, Vec2::new(p.x, p.z)))
    }

    /// The ground under feet at a place, no more than a step above them.
    #[must_use]
    pub fn ground(&self, p: [f32; 3]) -> f32 {
        let p = self.own(p);
        let at = Vec2::new(p.x, p.z);
        let floor = self.map(&self.floor, at);
        let from = p.y.max(floor) + STEP;
        let free = (0..=10).map(|k| from + 0.1 * k as f32).find(|y| self.rock(Vec3::new(at.x, *y, at.y)) >= 0.0);
        free.map_or(p.y, |y| self.surface(at, y)).max(floor)
    }

    /// Way up from that ground.
    #[must_use]
    pub fn up(&self, p: [f32; 3]) -> [f32; 3] {
        let g = 0.35;
        let y = self.ground(p);
        let near = |d: Vec3| self.clearance([p[0] + d.x, y + d.y, p[2] + d.z]);
        let slope = |d: Vec3| near(d * g) - near(d * -g);
        Vec3::new(slope(Vec3::X), slope(Vec3::Y), slope(Vec3::Z)).normalize_or(Vec3::Y).to_array()
    }

    /// Whether the ground at a place is sand.
    #[must_use]
    pub fn is_sand(&self, p: [f32; 3]) -> bool {
        self.bed(p[0], p[2]).is_some_and(|bed| self.ground(p) - bed < 0.06)
    }

    /// Whether a tree may stand at a place as far as the cliffs go: not on their beaches either.
    #[must_use]
    pub fn takes_tree(&self, x: f32, z: f32) -> bool {
        let beach = self.rim(x, z).is_some_and(|rim| (-28.0..0.0).contains(&rim)) && self.height(x, z).is_none_or(|y| y < 5.0);
        !beach && !self.is_bare(x, z)
    }

    /// Whether nothing may grow or lie at a place: on faces, at their edge and at their foot.
    #[must_use]
    pub fn is_bare(&self, x: f32, z: f32) -> bool {
        let Some(rim) = self.rim(x, z).filter(|rim| rim.abs() < REACH) else { return false };
        let near = |dx: f32, dz: f32| self.height(x + dx, z + dz);
        let steep = |a: Option<f32>, b: Option<f32>| a.zip(b).is_some_and(|(a, b)| (a - b).abs() > 2.0);
        (-6.0..2.0).contains(&rim) || steep(near(-1.5, 0.0), near(1.5, 0.0)) || steep(near(0.0, -1.5), near(0.0, 1.5))
    }

    /// Writes the cliffs.
    ///
    /// # Errors
    /// When the disk refuses.
    pub fn write(&self, out: &mut impl io::Write) -> io::Result<()> {
        let mut part = |bytes: &[u8]| {
            out.write_all(&(bytes.len() as u64).to_le_bytes())?;
            out.write_all(bytes)
        };
        part(bytemuck::cast_slice(&MAGIC))?;
        part(bytemuck::cast_slice(&[self.middle, self.low]))?;
        part(bytemuck::cast_slice(&self.size.map(|n| n as u64)))?;
        part(bytemuck::cast_slice(&self.floor))?;
        part(bytemuck::cast_slice(&self.top))?;
        part(bytemuck::cast_slice(&self.rim))?;
        part(&self.light)?;
        part(bytemuck::cast_slice(&self.bricks))?;
        part(bytemuck::cast_slice(self.distances.as_flattened()))?;
        for p in &self.pieces {
            part(bytemuck::cast_slice(&[p.corner[0], p.corner[1], p.level as i32]))?;
            part(bytemuck::cast_slice(&p.vertices))?;
            part(bytemuck::cast_slice(&p.triangles))?;
        }
        Ok(())
    }

    /// Reads what `write` wrote.
    ///
    /// # Errors
    /// When the bytes are not those of cliffs.
    pub fn read(mut bytes: &[u8]) -> io::Result<Self> {
        let bad = || io::Error::new(io::ErrorKind::InvalidData, "not a file of cliffs of this version");
        let mut part = || {
            let (head, rest) = bytes.split_first_chunk::<8>()?;
            let (own, rest) = rest.split_at_checked(usize::try_from(u64::from_le_bytes(*head)).ok()?)?;
            bytes = rest;
            Some(own)
        };
        let mut read = || {
            all::<u32>(part()).filter(|m| *m == MAGIC)?;
            let [middle, low] = all::<[f32; 2]>(part())?.try_into().ok()?;
            let size: [u64; 2] = all::<u64>(part())?.try_into().ok()?;
            let mut out = Self {
                middle,
                low,
                size: size.map(|n| n as usize),
                floor: all(part())?,
                top: all(part())?,
                rim: all(part())?,
                light: all(part())?,
                bricks: all(part())?,
                distances: part()?.chunks_exact(EDGE * EDGE * EDGE).map(|b| std::array::from_fn(|k| b[k] as i8)).collect(),
                pieces: Vec::new(),
            };
            while let Some(head) = part() {
                let [x, z, level] = all::<i32>(Some(head))?.try_into().ok()?;
                out.pieces.push(Piece { corner: [x, z], level: level as u32, vertices: all(part())?, triangles: all(part())? });
            }
            Some(out)
        };
        let out = read().ok_or_else(bad)?;
        let cells = out.size[0].checked_mul(out.size[1]).filter(|_| out.size.iter().all(|n| *n > BRICK as usize)).ok_or_else(bad)?;
        let maps = [out.floor.len(), out.top.len(), out.rim.len(), out.light.len()];
        let bricks = bricks_of(out.size).iter().product::<usize>();
        let known = |b: &u32| *b >= ROCK || (*b as usize) < out.distances.len();
        if maps != [cells; 4] || out.bricks.len() != bricks || !out.bricks.iter().all(known) {
            return Err(bad());
        }
        Ok(out)
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use arbrume_geology::{Coast, Map, Region, Rock};

    /// A stretch of 160 x 200 m with the sea in the south, over the seam of the world.
    fn stretch() -> (Crags, Grid) {
        let rock = Rock::new(&Region::named("algarve_like").unwrap(), 7).unwrap();
        let (low, size) = (Vec2::new(-80.0, -100.0), Vec2::new(160.0, 200.0));
        let coast = Coast::cut(&rock, low, size, 0.5, |at| at.y > 70.0);
        let middle = [16380.0, 0.0];
        let heights = Grid::from_fn(8192, |x, z| {
            let at = Vec2::new(gap(middle[0], x), z - middle[1]);
            if at.x.abs() > 90.0 || at.y.abs() > 110.0 {
                -20.0
            } else if coast.cliff.at(at) > 0.0 {
                coast.top(at)
            } else {
                coast.floor.at(at).max(coast.sand.at(at))
            }
        });
        let share = Map::from_fn([40, 50], 4.0, low, |_| 1.0);
        (Crags::new(&Cliffs { middle, rock, coast, share, start: None }, &heights).unwrap(), heights)
    }

    #[test]
    fn the_rock_holds_and_goes_over_into_the_height_map() {
        let (crags, heights) = stretch();
        let (mut foot, mut top, mut seam) = (0, 0, 0);
        for k in 0..crags.top.len() {
            let own = [(k % crags.size[0]) as f32 + crags.low[0], (k / crags.size[0]) as f32 + crags.low[1]];
            let (x, z) = (crate::grid::wrap(crags.middle[0] + own[0]), crags.middle[1] + own[1]);
            // The box itself ends the rock at its sides.
            if own[0].abs() > 60.0 || own[1].abs() > 80.0 || !crags.covers(x, z) {
                continue;
            }
            let (rim, height, bed) = (crags.rim(x, z).unwrap(), crags.height(x, z).unwrap(), crags.bed(x, z).unwrap());
            assert!(bed <= height + 0.01, "{bed} under {height}");
            seam += usize::from(x < 0.0);
            let feet = [x, height + 0.3, z];
            // Beside a lip the least step sideways falls to its foot.
            let level = [1, crags.size[0]].iter().all(|n| crags.top[k].abs_diff(crags.top[k + n]).max(crags.top[k].abs_diff(crags.top[k - n])) < 100);
            assert!(!level || (crags.ground(feet) - height).abs() < 0.8, "{} is not {height}", crags.ground(feet));
            if rim > REACH - 0.6 && rim < REACH {
                top += 1;
                let land = heights.sample_cubic(x, z);
                assert!((height - land).abs() < 0.6, "{height} beside {land}");
                assert!(crags.clearance([x, height - 2.0, z]) < 0.0);
                assert!(crags.clearance([x, height + 1.0, z]) > 0.0);
            }
            if rim < -8.0 && rim > -9.0 {
                foot += 1;
                assert!(crags.clearance([x, height + 1.0, z]) > 0.0);
            }
        }
        assert!(foot > 50 && top > 50 && seam > 50, "{foot} at the foot, {top} on top, {seam} past the seam");
    }

    #[test]
    fn cliffs_come_back_from_the_disk() {
        let (crags, _) = stretch();
        let mut bytes = Vec::new();
        crags.write(&mut bytes).unwrap();
        assert_eq!(Crags::read(&bytes).unwrap(), crags);
        assert!(Crags::read(&bytes[..bytes.len() / 3]).is_err());
        let finest: usize = crags.pieces.iter().filter(|p| p.level == 0).map(|p| p.triangles.len()).sum();
        let coarsest: usize = crags.pieces.iter().filter(|p| p.level == 3).map(|p| p.triangles.len()).sum();
        assert!(coarsest > 0 && finest > 20 * coarsest);
        assert!(crags.pieces.iter().all(|p| p.triangles.iter().all(|k| (*k as usize) < p.vertices.len())));
    }
}
