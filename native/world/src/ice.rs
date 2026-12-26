//! The ice at both ends of the world: a shelf that is ground like any other, and what floats
//! before it, floes and icebergs. All of it follows from the place alone, so no file lists it.
//!
//! The south mirrors the north only in kind: each has a front of its own. Every number is
//! chosen by eye.
use std::f32::consts::TAU;

use rayon::prelude::*;

use crate::grid::{DEPTH, Grid, WIDTH, draw, fbm, gap, noise, smoothstep, to_x, to_z, wrap};

/// Distance of the front of the shelf from the equator, in meters, where it is neither in a
/// bay nor on a cape.
const FRONT: f32 = 7700.0;
/// Farthest from the equator that a bay reaches: the ice still closes the world there.
const DEEPEST: f32 = 8060.0;
/// Where a warm current holds the northern ice back, x and half width in meters: the first
/// island lies before it.
const WARM: [f32; 2] = [-1200.0, 5200.0];
/// Width of the belt of floes before the front, in meters.
const BELT: f32 = 800.0;
/// Side of the cells that hold one floe at most, and of those that hold one iceberg at most.
pub const FLOE: f32 = 26.0;
pub const BERG: f32 = 420.0;
/// Corners of a floe.
pub const CORNERS: usize = 9;

/// How much the warm current is felt, from 0 to 1.
fn warm(x: f32, z: f32) -> f32 {
    if z < 0.0 { (-(gap(WARM[0], x) / WARM[1]).powi(2)).exp() } else { 0.0 }
}

/// Meters from the front of the shelf nearest to a place, positive on the ice.
#[must_use]
pub fn inside(x: f32, z: f32) -> f32 {
    // Noises of the two shelves differ, though both are read at the same distance from the pole.
    let side = if z < 0.0 { 0 } else { 40 };
    let far = z.abs();
    let bays = 330.0 * fbm(x, 0.0, 4200.0, 2, 1700 + side) + 90.0 * noise(x, 0.4 * far, 700.0, 1710 + side);
    let edge = 26.0 * fbm(x, far, 170.0, 3, 1720 + side);
    far - (FRONT + 300.0 * warm(x, z) + bays).min(DEEPEST) - edge
}

/// Height of the top of the shelf, `inland` meters from its front.
fn top(x: f32, z: f32, inland: f32) -> f32 {
    let rise = 0.055 * inland;
    let swell = 7.0 * fbm(x, z, 900.0, 2, 1730) + 1.6 * fbm(x, 3.0 * z, 60.0, 3, 1731);
    // Crevasses run along the front, where the ice stretches before it breaks.
    let line = noise(x, 3.2 * z, 260.0, 1732).abs();
    let crack = 1.0 - smoothstep(0.012, 0.045, line);
    let deep = 11.0 * crack * smoothstep(12.0, 40.0, inland) * (1.0 - smoothstep(260.0, 420.0, inland));
    26.0 + swell + rise - deep
}

/// Lays the shelves on the land and the sea floor.
pub fn lay(h: &mut Grid) {
    let (n, cell) = (h.n, h.cell());
    h.v.par_iter_mut().enumerate().for_each(|(k, y)| {
        let (x, z) = (to_x(k % n, cell), to_z(k / n, cell));
        if z.abs() < FRONT - 900.0 {
            return;
        }
        let d = inside(x, z);
        if d > -60.0 {
            // A cliff over the water; under it the foot goes down at a slant.
            let face = -14.0 + (top(x, z, d.max(0.0)) + 14.0) * smoothstep(-5.0, 6.0, d);
            let foot = -14.0 - 90.0 * smoothstep(-5.0, -60.0, d);
            *y = y.max(if d > -5.0 { face } else { foot });
        }
    });
}

/// Share of the sea under floes at a place, from 0 to about 0.95; 1 on the shelf.
#[must_use]
pub fn pack(x: f32, z: f32) -> f32 {
    if z.abs() < FRONT - 420.0 - 1.6 * BELT {
        return 0.0;
    }
    let d = inside(x, z);
    if d > 0.0 {
        return 1.0;
    }
    // The outer edge breaks into tongues, with lanes of open water behind.
    let ragged = -d + 420.0 * fbm(x, z, 800.0, 3, 1740);
    let lanes = 0.55 * smoothstep(0.12, 0.02, noise(x, 2.0 * z, 520.0, 1741).abs()) * smoothstep(260.0, 520.0, ragged);
    let belt = BELT * (1.0 - 0.45 * warm(x, z));
    (0.95 * smoothstep(belt, 0.35 * belt, ragged) - lanes).max(0.0)
}

/// A plate of sea ice: a polygon with its corners at `reach` in equal turns from `turn`.
#[derive(Debug, Clone, Copy, PartialEq)]
pub struct Floe {
    pub at: [f32; 2],
    pub reach: [f32; CORNERS],
    pub turn: f32,
    /// Height of its top over the water, in meters.
    pub free: f32,
}

impl Floe {
    /// The floe of a cell, counted from the seam and from the north edge.
    #[must_use]
    pub fn of(i: i32, j: i32) -> Option<Self> {
        let i = i.rem_euclid(columns(FLOE));
        let side = WIDTH / columns(FLOE) as f32;
        let dice = |c: u32| draw(i, j, 1750 + c);
        // Every other row is shifted, or the rows would show from the air.
        let row = 0.5 * (j.rem_euclid(2)) as f32;
        let at = [
            wrap((i as f32 + 0.5 + row + 0.75 * (dice(0) - 0.5)) * side - 0.5 * WIDTH),
            (j as f32 + 0.5 + 0.75 * (dice(1) - 0.5)) * side - 0.5 * DEPTH,
        ];
        let share = pack(at[0], at[1]);
        if share <= 0.02 || dice(2) > 1.25 * share + 0.05 || inside(at[0], at[1]) > -0.4 * side {
            return None;
        }
        // Where the ice is close the plates are large, and some have slid over others.
        let size = side * (0.20 + 0.36 * share) * (0.55 + 0.80 * dice(3).powf(1.5));
        let reach = std::array::from_fn(|k| size * (0.82 + 0.36 * dice(10 + k as u32)));
        Some(Self { at, reach, turn: dice(4) * TAU, free: 0.22 + 0.45 * dice(5) * dice(5) + 0.1 * share })
    }

    /// Distance from the edge at a place, negative within the floe, and the way out.
    #[must_use]
    pub fn edge(&self, x: f32, z: f32) -> (f32, [f32; 2]) {
        let p = [gap(self.at[0], x), z - self.at[1]];
        let corner = |k: usize| {
            let a = self.turn + (k % CORNERS) as f32 * TAU / CORNERS as f32;
            [a.cos() * self.reach[k % CORNERS], a.sin() * self.reach[k % CORNERS]]
        };
        let (mut best, mut out, mut within) = (f32::MAX, [1.0, 0.0], true);
        for k in 0..CORNERS {
            let (a, b) = (corner(k), corner(k + 1));
            let (way, to) = ([b[0] - a[0], b[1] - a[1]], [p[0] - a[0], p[1] - a[1]]);
            let t = ((way[0] * to[0] + way[1] * to[1]) / (way[0] * way[0] + way[1] * way[1])).clamp(0.0, 1.0);
            let off = [to[0] - way[0] * t, to[1] - way[1] * t];
            let d = off[0].hypot(off[1]);
            if d < best {
                let l = way[0].hypot(way[1]);
                (best, out) = (d, [way[1] / l, -way[0] / l]);
            }
            within &= way[0] * to[1] - way[1] * to[0] > 0.0;
        }
        (if within { -best } else { best }, out)
    }

    /// Farthest corner.
    #[must_use]
    pub fn radius(&self) -> f32 {
        self.reach.iter().copied().fold(0.0, f32::max)
    }
}

/// Iceberg: a block broken from the shelf.
#[derive(Debug, Clone, Copy, PartialEq)]
pub struct Berg {
    pub at: [f32; 2],
    /// Which of the shapes it has.
    pub shape: usize,
    /// Mean radius at the water and height over it, in meters.
    pub radius: f32,
    pub height: f32,
    pub turn: f32,
}

/// Shapes of icebergs: the first half are tables, the others peaks.
pub const SHAPES: usize = 6;

impl Berg {
    #[must_use]
    pub fn of(i: i32, j: i32) -> Option<Self> {
        let i = i.rem_euclid(columns(BERG));
        let side = WIDTH / columns(BERG) as f32;
        let dice = |c: u32| draw(i, j, 1780 + c);
        let at = [(i as f32 + 0.2 + 0.6 * dice(0)) * side - 0.5 * WIDTH, (j as f32 + 0.2 + 0.6 * dice(1)) * side - 0.5 * DEPTH];
        // Most stand among the floes; a few have drifted towards the warmer sea.
        let out = -inside(at[0], at[1]);
        let share = 0.55 * smoothstep(1700.0 - 900.0 * warm(at[0], at[1]), 450.0, out);
        if out < 110.0 || dice(2) > share {
            return None;
        }
        let size = dice(3).powi(2) * smoothstep(2000.0, 300.0, out).max(0.25);
        let shape = (dice(4) * SHAPES as f32) as usize;
        let table = shape < SHAPES / 2;
        let radius = 9.0 + 46.0 * size;
        let height = if table { 7.0 + 17.0 * size } else { 0.75 * radius + 4.0 };
        Some(Self { at, shape, radius, height, turn: dice(5) * TAU })
    }

    /// Radius at the water in a direction from its middle, before it is turned.
    #[must_use]
    pub fn outline(shape: usize, angle: f32) -> f32 {
        let wave = |k: u32| {
            let (a, p) = (draw(shape as i32, k as i32, 1790), draw(shape as i32, k as i32, 1791) * TAU);
            a * ((k + 1) as f32 * angle + p).sin()
        };
        1.0 + 0.16 * wave(1) + 0.12 * wave(2) + 0.08 * wave(4) + 0.05 * wave(6)
    }

    /// Distance from its side at a place, negative within, and the way out.
    #[must_use]
    pub fn edge(&self, x: f32, z: f32) -> (f32, [f32; 2]) {
        let (dx, dz) = (gap(self.at[0], x), z - self.at[1]);
        let r = dx.hypot(dz).max(0.01);
        (r - self.radius * Self::outline(self.shape, dz.atan2(dx) - self.turn), [dx / r, dz / r])
    }
}

/// Cells of about `side` meters around the world.
#[must_use]
pub fn columns(side: f32) -> i32 {
    (WIDTH / side).round() as i32
}

/// The cells of `side` meters within `reach` of a place, their columns not wrapped.
pub fn cells(x: f32, z: f32, reach: f32, side: f32) -> impl Iterator<Item = (i32, i32)> {
    let wide = WIDTH / columns(side) as f32;
    let at = |v: f32| (v / wide).floor() as i32;
    let (i0, i1) = (at(x - reach + 0.5 * WIDTH), at(x + reach + 0.5 * WIDTH));
    let (j0, j1) = (at(z - reach + 0.5 * DEPTH), at(z + reach + 0.5 * DEPTH));
    (j0..=j1).flat_map(move |j| (i0..=i1).map(move |i| (i, j)))
}

/// What a round body of `radius` at a place runs into: how deep it is in the ice, and the way
/// out. `floes` is false for a swimmer, who climbs them; `afloat` tells which bergs are there.
#[must_use]
pub fn touch(x: f32, z: f32, radius: f32, floes: bool, afloat: impl Fn(&Berg) -> bool) -> Option<(f32, [f32; 2])> {
    if z.abs() < FRONT - 2700.0 {
        return None;
    }
    let mut worst = (0.0, [0.0; 2]);
    let mut meet = |(d, out): (f32, [f32; 2])| {
        if radius - d > worst.0 {
            worst = (radius - d, out);
        }
    };
    let d = -inside(x, z);
    if d < radius + 8.0 {
        let slope = [inside(x + 2.0, z) - inside(x - 2.0, z), inside(x, z + 2.0) - inside(x, z - 2.0)];
        let l = slope[0].hypot(slope[1]).max(1e-3);
        // The foot of the cliff stands a little out into the water.
        meet((d - 6.0, [-slope[0] / l, -slope[1] / l]));
    }
    for (i, j) in cells(x, z, 75.0 + radius, BERG) {
        Berg::of(i, j).into_iter().filter(&afloat).for_each(|b| meet(b.edge(x, z)));
    }
    if floes {
        for (i, j) in cells(x, z, 32.0 + radius, FLOE) {
            Floe::of(i, j).into_iter().for_each(|f| meet(f.edge(x, z)));
        }
    }
    (worst.0 > 0.0).then_some(worst)
}

/// The floe under a place.
#[must_use]
pub fn floe_at(x: f32, z: f32) -> Option<Floe> {
    if pack(x, z) <= 0.0 && z.abs() < FRONT - 1700.0 {
        return None;
    }
    cells(x, z, 32.0, FLOE).filter_map(|(i, j)| Floe::of(i, j)).find(|f| f.edge(x, z).0 < 0.0)
}

/// Whether a place in the world lies on a shelf.
#[must_use]
pub fn on_shelf(x: f32, z: f32) -> bool {
    z.abs() > FRONT - 900.0 && inside(wrap(x), z) > -4.0
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn the_ice_closes_around_the_world() {
        for k in 0..340 {
            let z = 6100.0 + k as f32 * 6.0;
            for z in [z, -z] {
                assert!((inside(0.5 * WIDTH - 0.01, z) - inside(0.01 - 0.5 * WIDTH, z)).abs() < 0.1);
                assert!((pack(0.5 * WIDTH - 0.01, z) - pack(0.01 - 0.5 * WIDTH, z)).abs() < 0.01);
            }
        }
        assert_eq!(Floe::of(columns(FLOE) + 5, 3), Floe::of(5, 3));
        assert_eq!(Berg::of(columns(BERG) + 5, 0), Berg::of(5, 0));
    }

    #[test]
    fn a_shelf_stands_in_cliffs_over_the_whole_width() {
        let mut h = Grid::new(4096, -100.0);
        lay(&mut h);
        for x in (0..256).map(|k| k as f32 * 128.0 - 0.5 * WIDTH) {
            for south in [-1.0, 1.0] {
                assert!(h.sample(x, south * 8150.0) > 15.0);
                assert_eq!(h.sample(x, south * 6900.0), -100.0);
                let front = (0..1230).map(|k| south * (6900.0 + k as f32)).find(|z| h.sample(x, *z) > 0.0).expect("a front");
                assert!(h.sample(x, front + south * 24.0) > 10.0, "a cliff at {x}, {front}");
            }
        }
    }

    /// Sails a hull of 2.3 m poleward, pushed out of what it meets and round it.
    #[test]
    fn no_boat_reaches_the_shelf() {
        for start in 0..60 {
            for south in [-1.0, 1.0] {
                let (mut x, mut z) = (start as f32 * 500.0 - 15_000.0, south * 6000.0);
                for step in 0..8000 {
                    // Tries to get round by slanting one way, then the other.
                    x += if step / 900 % 2 == 0 { 0.25 } else { -0.25 };
                    z += south * 0.5;
                    if let Some((deep, out)) = touch(x, z, 1.2, true, |_| true) {
                        x += out[0] * deep;
                        z += out[1] * deep;
                    }
                }
                assert!(inside(x, z) < 0.0, "through at {x}, {z}");
            }
        }
    }

    #[test]
    fn a_floe_knows_its_edge() {
        let f = Floe { at: [0.5 * WIDTH - 1.0, 0.0], reach: [10.0; CORNERS], turn: 0.3, free: 0.4 };
        assert!(f.edge(1.0 - 0.5 * WIDTH, 0.0).0 < -6.0);
        let (d, out) = f.edge(15.0 - 0.5 * WIDTH, 0.0);
        assert!((5.9..7.0).contains(&d) && out[0] > 0.9, "{d} {out:?}");
    }
}
