//! The landmarks of `sites.rs`: a needle and an arch of rock, the stump of a giant tree, a tower of
//! ice. Each is a solid given by the distance to its surface, which is both drawn and walked into.
//!
//! `x` runs across the way that the site looks, `z` along it, `y` up from the foot. The shapes are
//! made by eye.
use std::f32::consts::TAU;

use rayon::prelude::*;

use crate::grid::{draw, smoothstep};

/// The shapes below are written for a smaller size: this makes them show from 3 km.
const SCALE: f32 = 1.8;
/// How far the solids go on under their foot, in meters.
const ROOT: f32 = 16.0 * SCALE;

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Form {
    Needle,
    Arch,
    Stump,
    Tower,
}

impl Form {
    /// The form of a site of `world.json`, if something stands there.
    #[must_use]
    pub fn named(name: &str) -> Option<Self> {
        Some(match name {
            "needle" => Self::Needle,
            "arch" => Self::Arch,
            "stump" => Self::Stump,
            "tower" => Self::Tower,
            _ => return None,
        })
    }

    /// Height over the foot, in meters.
    #[must_use]
    pub fn tall(self) -> f32 {
        SCALE
            * match self {
                Self::Needle => 78.0,
                Self::Arch => 58.0,
                Self::Stump => 52.0,
                Self::Tower => 74.0,
            }
    }

    /// Half the size of the box that holds it, across and along.
    #[must_use]
    pub fn reach(self) -> [f32; 2] {
        match self {
            Self::Needle => [26.0, 22.0],
            Self::Arch => [40.0, 17.0],
            Self::Stump => [32.0, 32.0],
            Self::Tower => [24.0, 24.0],
        }
        .map(|v| v * SCALE)
    }

    /// About the distance to the surface, negative inside.
    #[must_use]
    pub fn distance(self, p: [f32; 3]) -> f32 {
        let fine = 0.8 * noise(p.map(|v| v / 4.5), 71) + 0.4 * noise(p.map(|v| v / 1.9), 72);
        let p = p.map(|v| v / SCALE);
        SCALE
            * match self {
                Self::Needle => needle(p),
                Self::Arch => arch(p),
                Self::Stump => stump(p),
                Self::Tower => tower(p),
            }
            + if self == Self::Tower { 0.0 } else { fine }
    }

    /// The way out of the surface at a place.
    #[must_use]
    pub fn normal(self, p: [f32; 3]) -> [f32; 3] {
        let e = 0.3;
        let d = |x: f32, y: f32, z: f32| self.distance([p[0] + x, p[1] + y, p[2] + z]);
        let n = [d(e, 0.0, 0.0) - d(-e, 0.0, 0.0), d(0.0, e, 0.0) - d(0.0, -e, 0.0), d(0.0, 0.0, e) - d(0.0, 0.0, -e)];
        let l = (n[0] * n[0] + n[1] * n[1] + n[2] * n[2]).sqrt().max(1e-5);
        n.map(|v| v / l)
    }

    /// Moves a round body of `radius` that stands at `p` out sideways.
    #[must_use]
    pub fn push(self, p: [f32; 3], radius: f32) -> Option<[f32; 2]> {
        let [across, along] = self.reach();
        if p[0].abs() > across + 2.0 || p[2].abs() > along + 2.0 || p[1] > self.tall() + 2.0 {
            return None;
        }
        let mut breast = [p[0], p[1] + 1.0, p[2]];
        // In a cleft the way out of one side leads into the other: a few steps settle it.
        for _ in 0..12 {
            let deep = radius - self.distance(breast);
            if deep < 0.01 {
                break;
            }
            let n = self.normal(breast);
            let l = n[0].hypot(n[2]);
            // Straight above or below a surface any way out is good.
            let out = if l > 0.05 { [n[0] / l, n[2] / l] } else { [1.0, 0.0] };
            breast = [breast[0] + out[0] * deep, breast[1], breast[2] + out[1] * deep];
        }
        let moved = [breast[0] - p[0], breast[2] - p[2]];
        (moved != [0.0; 2]).then_some(moved)
    }
}

/// Smooth random values in `[-1, 1]`, one feature per unit.
fn noise(p: [f32; 3], seed: u32) -> f32 {
    let cell = p.map(f32::floor);
    let f: [f32; 3] = std::array::from_fn(|a| {
        let t = p[a] - cell[a];
        t * t * (3.0 - 2.0 * t)
    });
    let at = |i: i32, j: i32, k: i32| {
        draw(cell[0] as i32 + i, cell[2] as i32 + k, seed.wrapping_add((cell[1] as i32 + j) as u32).wrapping_mul(7919))
    };
    let mix = |a: f32, b: f32, t: f32| a + (b - a) * t;
    let layer = |j: i32| mix(mix(at(0, j, 0), at(1, j, 0), f[0]), mix(at(0, j, 1), at(1, j, 1), f[0]), f[2]);
    2.0 * mix(layer(0), layer(1), f[1]) - 1.0
}

/// Lumps of the size `length`, with finer ones upon them.
fn rough(p: [f32; 3], length: f32, seed: u32) -> f32 {
    let at = |s: f32| p.map(|v| v / s);
    0.6 * noise(at(length), seed) + 0.28 * noise(at(length * 0.43), seed + 1) + 0.14 * noise(at(length * 0.19), seed + 2)
}

/// Union with a rounded seam.
fn join(a: f32, b: f32, soft: f32) -> f32 {
    let h = (0.5 + 0.5 * (b - a) / soft).clamp(0.0, 1.0);
    b + (a - b) * h - soft * h * (1.0 - h)
}

/// Beds of rock of uneven hardness: the soft ones stand back.
fn beds(p: [f32; 3], seed: u32) -> f32 {
    let y = p[1] + 0.12 * p[0] + 1.5 * noise([p[0] / 14.0, 0.0, p[2] / 14.0], seed);
    let hard = noise([0.5, y / 4.2, 0.5], seed + 5) + 0.5 * noise([0.5, y / 1.7, 0.5], seed + 6);
    smoothstep(-0.5, 0.5, hard) - 0.5
}

fn needle(p: [f32; 3]) -> f32 {
    let spire = |at: [f32; 2], lean: [f32; 2], tall: f32, wide: f32| {
        let t = (p[1] / tall).clamp(-0.3, 1.0);
        let (x, z) = (p[0] - at[0] - lean[0] * t * t, p[2] - at[1] - lean[1] * t);
        let r = wide * ((1.0 - t).powf(0.62) * 0.86 + 0.10 * (1.0 - smoothstep(0.9, 1.0, t))) + 3.5 * smoothstep(0.16, -0.1, t);
        ((x * 0.92).hypot(z * 1.12) - r).max(p[1] - tall) * 0.8
    };
    let body = join(spire([0.0, 0.0], [4.0, -2.0], 77.0, 10.0), spire([12.0, 3.0], [2.0, 2.0], 33.0, 6.5), 2.5);
    body + 1.5 * rough(p, 11.0, 31) - 0.9 * beds(p, 32)
}

fn arch(p: [f32; 3]) -> f32 {
    let y = p[1];
    // A wall with sloping ends and an uneven crest, and the hole that the sea once cut.
    let crest = 54.0 - 0.010 * (p[0] + 4.0).powi(2);
    let wide = 33.0 - 0.22 * y;
    let thick = 9.5 - 0.055 * y + 2.0 * smoothstep(10.0, -4.0, y);
    let wall = (p[0].abs() - wide).max(p[2].abs() - thick).max(y - crest) * 0.85;
    let (u, v) = ((p[0] - 1.5) / 14.5, (y - 6.0) / 30.0);
    let round = (u * u + v * v).sqrt();
    let hole = (round - 1.0) * 14.5 * 0.8;
    wall.max(-hole) + 1.7 * rough(p, 12.0, 41) - 0.9 * beds(p, 42)
}

fn stump(p: [f32; 3]) -> f32 {
    let (a, r) = (p[2].atan2(p[0]), p[0].hypot(p[2]));
    let y = p[1];
    // Buttresses run out into the roots, more of them the lower.
    let ribs = (a * 7.0 + 1.3 * (2.0 * a + 0.6).sin()).cos();
    let foot = (-y.max(-6.0) / 7.5).exp();
    let bole = 12.0 - 0.045 * y + foot * (4.2 + 4.0 * ribs) + 0.55 * ribs;
    // Furrows of the bark, as deep as a man.
    let bark = 0.5 * noise([a * 11.0 / TAU * 4.0, y / 16.0, 0.0], 51) + 0.25 * noise([a * 90.0 / TAU, y / 9.0, 3.0], 52);
    let side = (r - bole - if r > 6.0 { bark } else { 0.0 }) * 0.75;
    // It broke in long splinters, higher on one side.
    let ragged = |n: f32, s: u32| noise([a.cos() * n, 0.0, a.sin() * n], s);
    let broken = 38.0 + 8.0 * (a - 0.8).cos() + 4.0 * ragged(2.3, 53) + 3.0 * ragged(6.0, 54);
    let hollow = (8.6 - r + 0.8 * noise([p[0] / 3.0, y / 9.0, p[2] / 3.0], 55)).min(y - 17.0 - 0.3 * r);
    side.max((y - broken) * 0.35).max(hollow * 0.8)
}

fn tower(p: [f32; 3]) -> f32 {
    // Blades of ice with flat faces that lean on each other.
    let blade = |at: [f32; 2], lean: [f32; 2], tall: f32, wide: f32, turn: f32| {
        let (x, z) = (p[0] - at[0] - lean[0] * p[1], p[2] - at[1] - lean[1] * p[1]);
        let sides = (0..6).map(|k| {
            let b = turn + k as f32 * TAU / 6.0;
            let w = wide * (0.75 + 0.5 * draw(k, turn.to_bits() as i32, 61));
            x * b.cos() + z * b.sin() - w * (1.0 - p[1] / tall).max(-0.2)
        });
        sides.fold(f32::MIN, f32::max) * 0.95
    };
    let all = [
        blade([0.0, 0.0], [0.03, 0.02], 76.0, 9.5, 0.3),
        blade([-7.0, 3.0], [-0.05, 0.02], 48.0, 7.5, 0.9),
        blade([6.5, -4.0], [0.08, -0.05], 37.0, 7.0, 0.5),
        blade([2.0, 9.0], [0.02, 0.12], 22.0, 5.5, 1.3),
    ];
    all.into_iter().fold(f32::MAX, f32::min) + 0.35 * noise(p.map(|v| v / 7.0), 62)
}

/// The surface: points, normals and triangles, clockwise as Godot wants them.
pub struct Surface {
    pub points: Vec<[f32; 3]>,
    pub normals: Vec<[f32; 3]>,
    pub triangles: Vec<u32>,
}

/// Cuts the surface out of cells of `cell` meters by surface nets (Gibson 1998).
#[must_use]
pub fn surface(form: Form, cell: f32) -> Surface {
    let [across, along] = form.reach();
    let from = [-across, -ROOT, -along];
    let count = |size: f32| (size / cell).ceil() as usize + 1;
    let (nx, ny, nz) = (count(2.0 * across), count(ROOT + form.tall() + 6.0), count(2.0 * along));
    let id = |i: usize, j: usize, k: usize| (k * ny + j) * nx + i;
    let place = |i: usize, j: usize, k: usize| [i, j, k].map(|v| v as f32 * cell);
    let field: Vec<f32> = (0..nx * ny * nz)
        .into_par_iter()
        .map(|c| {
            let p = place(c % nx, c / nx % ny, c / nx / ny);
            form.distance([p[0] + from[0], p[1] + from[1], p[2] + from[2]])
        })
        .collect();
    let mut out = Surface { points: Vec::new(), normals: Vec::new(), triangles: Vec::new() };
    let mut own = vec![u32::MAX; field.len()];
    for c in 0..field.len() {
        let (i, j, k) = (c % nx, c / nx % ny, c / nx / ny);
        if i + 1 >= nx || j + 1 >= ny || k + 1 >= nz {
            continue;
        }
        let corner = |n: usize| (i + (n & 1), j + (n >> 1 & 1), k + (n >> 2));
        let value = |n: usize| {
            let (a, b, c) = corner(n);
            field[id(a, b, c)]
        };
        let (mut sum, mut hits) = ([0.0; 3], 0.0);
        for (a, b) in (0..8).flat_map(|a| [1, 2, 4].into_iter().filter(move |s| a & s == 0).map(move |s| (a, a | s))) {
            let (u, v) = (value(a), value(b));
            if (u < 0.0) != (v < 0.0) {
                let t = u / (u - v);
                let (p, q) = (corner(a), corner(b));
                let (p, q) = (place(p.0, p.1, p.2), place(q.0, q.1, q.2));
                (0..3).for_each(|x| sum[x] += p[x] + (q[x] - p[x]) * t);
                hits += 1.0;
            }
        }
        if hits > 0.0 {
            own[c] = out.points.len() as u32;
            out.points.push(std::array::from_fn(|x| sum[x] / hits + from[x]));
        }
    }
    for c in 0..field.len() {
        let (i, j, k) = (c % nx, c / nx % ny, c / nx / ny);
        if i == 0 || j == 0 || k == 0 || i + 1 >= nx || j + 1 >= ny || k + 1 >= nz {
            continue;
        }
        // The four cells about an edge that the surface cuts, for the edges along x, y and z.
        let rings = [
            (id(i + 1, j, k), [id(i, j - 1, k - 1), id(i, j, k - 1), id(i, j, k), id(i, j - 1, k)]),
            (id(i, j + 1, k), [id(i - 1, j, k - 1), id(i - 1, j, k), id(i, j, k), id(i, j, k - 1)]),
            (id(i, j, k + 1), [id(i - 1, j - 1, k), id(i, j - 1, k), id(i, j, k), id(i - 1, j, k)]),
        ];
        for (end, ring) in rings {
            let (here, there) = (field[c] < 0.0, field[end] < 0.0);
            let q = ring.map(|r| own[r]);
            if here != there && q.iter().all(|v| *v != u32::MAX) {
                let [a, b, c, d] = q;
                out.triangles.extend(if here { [a, c, b, a, d, c] } else { [a, b, c, a, c, d] });
            }
        }
    }
    out.normals = out.points.par_iter().map(|p| form.normal(*p)).collect();
    out
}

#[cfg(test)]
mod tests {
    use super::*;

    const ALL: [Form; 4] = [Form::Needle, Form::Arch, Form::Stump, Form::Tower];

    #[test]
    fn the_surfaces_are_as_tall_as_told_and_face_out() {
        for form in ALL {
            let s = surface(form, 2.0);
            let top = s.points.iter().map(|p| p[1]).fold(0.0, f32::max);
            assert!((top - form.tall()).abs() < 7.0 * SCALE, "{form:?}: {top}");
            let [across, along] = form.reach();
            let free = s.points.iter().filter(|p| p[1] > -4.0 * SCALE).all(|p| p[0].abs() < across - 0.5 && p[2].abs() < along - 0.5);
            assert!(free, "{form:?} is cut off by its box");
            let good = s.triangles.chunks(3).filter(|t| {
                let [a, b, c] = [0, 1, 2].map(|k| s.points[t[k] as usize]);
                let (u, v): ([f32; 3], [f32; 3]) = (std::array::from_fn(|x| b[x] - a[x]), std::array::from_fn(|x| c[x] - a[x]));
                let n = [u[1] * v[2] - u[2] * v[1], u[2] * v[0] - u[0] * v[2], u[0] * v[1] - u[1] * v[0]];
                let own = s.normals[t[0] as usize];
                n[0] * own[0] + n[1] * own[1] + n[2] * own[2] <= 0.0
            });
            let share = good.count() as f32 * 3.0 / s.triangles.len() as f32;
            assert!(share > 0.95, "{form:?}: {share} of the faces are clockwise");
        }
    }

    #[test]
    fn a_walker_does_not_get_in_but_passes_under_the_arch() {
        for form in ALL {
            for k in 0..48 {
                let (s, c) = (k as f32 * TAU / 48.0).sin_cos();
                let mut p = [100.0 * c, 0.0, 100.0 * s];
                for _ in 0..700 {
                    p = [p[0] - 0.15 * c, 0.0, p[2] - 0.15 * s];
                    if let Some(out) = form.push(p, 0.35) {
                        p = [p[0] + out[0], 0.0, p[2] + out[1]];
                    }
                }
                assert!(form.distance([p[0], 1.0, p[2]]) > 0.25, "{form:?}: inside at {p:?}");
            }
        }
        let through = (0..140).all(|k| Form::Arch.push([2.7, 0.0, k as f32 * 0.5 - 35.0], 0.35).is_none());
        assert!(through);
    }
}
