//! Grids of the world and coherent noise. From west to east the world closes on itself: `x`
//! repeats over [`WIDTH`]. From north to south it ends at the poles, where `z` is clamped.

use rayon::prelude::*;

/// Way around the world, in meters. The world is centred on the origin, `x` east, `z` south.
pub const WIDTH: f32 = 32_768.0;
/// Way from the north to the south edge, in meters.
pub const DEPTH: f32 = 16_384.0;

/// The same place with `x` in `[-WIDTH / 2, WIDTH / 2)`.
#[must_use]
pub fn wrap(x: f32) -> f32 {
    if (-0.5 * WIDTH..0.5 * WIDTH).contains(&x) {
        return x;
    }
    let turned = x - WIDTH * (x / WIDTH + 0.5).floor();
    // Just west of the seam the sum can round up to it.
    if turned >= 0.5 * WIDTH { -0.5 * WIDTH } else { turned }
}

/// Shortest way from `a` to `b` in x, positive towards the east.
#[must_use]
pub fn gap(a: f32, b: f32) -> f32 {
    wrap(b - a)
}

/// `n` columns and half as many rows of samples over the whole world, at the centers of
/// square cells, row by row from the north-west.
#[derive(Debug, Clone)]
pub struct Grid {
    /// Number of columns.
    pub n: usize,
    pub v: Vec<f32>,
}

impl Grid {
    pub fn new(n: usize, value: f32) -> Self {
        Self { n, v: vec![value; n * n / 2] }
    }

    /// A grid filled by `f(x, z)` in meters.
    pub fn from_fn(n: usize, f: impl Fn(f32, f32) -> f32 + Sync) -> Self {
        let cell = WIDTH / n as f32;
        let v = (0..n * n / 2)
            .into_par_iter()
            .map(|k| f(to_x(k % n, cell), to_z(k / n, cell)))
            .collect();
        Self { n, v }
    }

    #[must_use]
    pub fn rows(&self) -> usize {
        self.n / 2
    }

    pub fn cell(&self) -> f32 {
        WIDTH / self.n as f32
    }

    pub fn at(&self, i: usize, j: usize) -> f32 {
        self.v[j * self.n + i]
    }

    /// Value at a point in meters, bilinear between cell centers.
    pub fn sample(&self, x: f32, z: f32) -> f32 {
        let (i, fx) = self.column(x);
        let (j, fz) = self.row(z);
        let (e, s) = (self.east(i, 1), self.south(j, 1));
        let top = self.at(i, j) * (1.0 - fx) + self.at(e, j) * fx;
        let bottom = self.at(i, s) * (1.0 - fx) + self.at(e, s) * fx;
        top * (1.0 - fz) + bottom * fz
    }

    /// The last column whose center is west of `x`, and the share of the way to the next.
    fn column(&self, x: f32) -> (usize, f32) {
        let u = x / self.cell() - 0.5;
        ((u.floor() as i32 + self.n as i32 / 2).rem_euclid(self.n as i32) as usize, u - u.floor())
    }

    fn row(&self, z: f32) -> (usize, f32) {
        let u = ((z + DEPTH * 0.5) / self.cell() - 0.5).clamp(0.0, (self.rows() - 1) as f32);
        (u as usize, u.fract())
    }

    /// The column `d` cells east of `i`, around the world.
    fn east(&self, i: usize, d: isize) -> usize {
        (i as isize + d).rem_euclid(self.n as isize) as usize
    }

    /// The row `d` cells south of `j`, or the last one.
    fn south(&self, j: usize, d: isize) -> usize {
        (j as isize + d).clamp(0, self.rows() as isize - 1) as usize
    }

    /// Smooth (Catmull-Rom) interpolation, for upsampling heights without creases.
    pub fn sample_cubic(&self, x: f32, z: f32) -> f32 {
        let (i, fx) = self.column(x);
        let (j, fz) = self.row(z);
        let row = |dj: isize| {
            let p = |di: isize| self.at(self.east(i, di), self.south(j, dj));
            catmull([p(-1), p(0), p(1), p(2)], fx)
        };
        catmull([row(-1), row(0), row(1), row(2)], fz)
    }

    pub fn resampled(&self, n: usize) -> Self {
        Self::from_fn(n, |x, z| self.sample(x, z))
    }

    /// Mean of blocks of `k` x `k` cells.
    pub fn reduced(&self, k: usize) -> Self {
        let n = self.n / k;
        let v = (0..n * n / 2)
            .into_par_iter()
            .map(|c| {
                let (i, j) = (c % n * k, c / n * k);
                (0..k * k).map(|d| self.at(i + d % k, j + d / k)).sum::<f32>() / (k * k) as f32
            })
            .collect();
        Self { n, v }
    }

    /// Rise per meter east and south.
    pub fn gradient(&self, i: usize, j: usize) -> [f32; 2] {
        let (n, s) = (self.south(j, -1), self.south(j, 1));
        let c = self.cell();
        [
            (self.at(self.east(i, 1), j) - self.at(self.east(i, -1), j)) / (2.0 * c),
            (self.at(i, s) - self.at(i, n)) / ((s - n) as f32 * c),
        ]
    }

    pub fn map(&self, f: impl Fn(f32) -> f32 + Sync) -> Self {
        Self { n: self.n, v: self.v.par_iter().map(|v| f(*v)).collect() }
    }

    /// Repeated 3 x 3 box mean, about a Gaussian of `passes` cells squared variance x 2/3.
    pub fn blurred(&self, passes: usize) -> Self {
        let n = self.n;
        let mut from = self.v.clone();
        let mut to = from.clone();
        for _ in 0..passes {
            to.par_iter_mut().enumerate().for_each(|(k, out)| {
                let (i, row) = (k % n, k - k % n);
                *out = (from[row + self.east(i, -1)] + from[k] + from[row + self.east(i, 1)]) / 3.0;
            });
            std::mem::swap(&mut from, &mut to);
            to.par_iter_mut().enumerate().for_each(|(k, out)| {
                let (i, j) = (k % n, k / n);
                *out = (from[self.south(j, -1) * n + i] + from[k] + from[self.south(j, 1) * n + i]) / 3.0;
            });
            std::mem::swap(&mut from, &mut to);
        }
        Self { n, v: from }
    }
}

/// x of the center of column `i`, in meters.
pub fn to_x(i: usize, cell: f32) -> f32 {
    (i as f32 + 0.5) * cell - WIDTH * 0.5
}

/// z of the center of row `j`, in meters.
pub fn to_z(j: usize, cell: f32) -> f32 {
    (j as f32 + 0.5) * cell - DEPTH * 0.5
}

/// The cell that holds a place, on a map of `n` columns and half as many rows.
#[must_use]
pub fn cell_of(x: f32, z: f32, n: usize) -> usize {
    let cell = WIDTH / n as f32;
    let i = ((x / cell).floor() as i64 + n as i64 / 2).rem_euclid(n as i64) as usize;
    let j = (((z + DEPTH * 0.5) / cell).max(0.0) as usize).min(n / 2 - 1);
    j * n + i
}

fn catmull(p: [f32; 4], t: f32) -> f32 {
    let a = 2.0 * p[1] + (p[2] - p[0]) * t;
    let b = (2.0 * p[0] - 5.0 * p[1] + 4.0 * p[2] - p[3]) * t * t;
    let c = (3.0 * (p[1] - p[2]) + p[3] - p[0]) * t * t * t;
    0.5 * (a + b + c)
}

/// 32 well-mixed bits of a lattice point.
pub fn hash(x: i32, z: i32, seed: u32) -> u32 {
    let mut h = (x as u32).wrapping_mul(0x9E37_79B1) ^ (z as u32).wrapping_mul(0x85EB_CA77) ^ seed.wrapping_mul(0xC2B2_AE3D);
    h = (h ^ (h >> 15)).wrapping_mul(0x2C1B_3C6D);
    h = (h ^ (h >> 12)).wrapping_mul(0x297A_2D39);
    h ^ (h >> 15)
}

/// A uniform draw in `[0, 1)`.
pub fn draw(x: i32, z: i32, seed: u32) -> f32 {
    (hash(x, z, seed) >> 8) as f32 / 16_777_216.0
}

/// Gradient noise in about `[-1, 1]` at a place in meters, one feature per `length` meters:
/// rounded, so that a whole number of features goes around the world.
pub fn noise(x: f32, z: f32, length: f32, seed: u32) -> f32 {
    let around = (WIDTH / length).round().max(1.0);
    let scale = around / WIDTH;
    let (x, z) = (wrap(x) * scale, z * scale);
    let (ix, iz) = (x.floor(), z.floor());
    let (fx, fz) = (x - ix, z - iz);
    let corner = |dx: i32, dz: i32| {
        let angle = draw((ix as i32 + dx).rem_euclid(around as i32), iz as i32 + dz, seed) * std::f32::consts::TAU;
        angle.cos() * (fx - dx as f32) + angle.sin() * (fz - dz as f32)
    };
    let fade = |t: f32| t * t * t * (t * (t * 6.0 - 15.0) + 10.0);
    let (u, v) = (fade(fx), fade(fz));
    let top = corner(0, 0) * (1.0 - u) + corner(1, 0) * u;
    let bottom = corner(0, 1) * (1.0 - u) + corner(1, 1) * u;
    1.5 * (top * (1.0 - v) + bottom * v)
}

/// Sum of `octaves` of noise, the first with features of `length` meters, each twice as fine
/// and half as strong as the one before.
pub fn fbm(x: f32, z: f32, length: f32, octaves: u32, seed: u32) -> f32 {
    let (mut sum, mut length, mut weight) = (0.0, length, 0.5);
    for o in 0..octaves {
        sum += weight * noise(x, z, length, seed.wrapping_add(o * 101));
        length /= 2.03;
        weight *= 0.5;
    }
    sum
}

pub fn smoothstep(a: f32, b: f32, x: f32) -> f32 {
    let t = ((x - a) / (b - a)).clamp(0.0, 1.0);
    t * t * (3.0 - 2.0 * t)
}

#[cfg(test)]
mod tests {
    use super::*;

    const HALF: f32 = WIDTH * 0.5;

    /// A field that closes around the world, and one step of it.
    fn wavy(x: f32, z: f32) -> f32 {
        (x / WIDTH * 3.0 * std::f32::consts::TAU + 0.7).sin() * 50.0 + z * 0.01
    }

    #[test]
    fn places_wrap_around_the_world() {
        assert_eq!(wrap(0.0), 0.0);
        assert_eq!(wrap(HALF), -HALF);
        assert_eq!(wrap(-HALF), -HALF);
        assert_eq!(wrap(HALF + 10.0), 10.0 - HALF);
        assert_eq!(wrap(-HALF - 10.0), HALF - 10.0);
        assert_eq!(wrap(5.0 * WIDTH + 3.0), 3.0);
        for k in 0..2000 {
            let x = wrap(-HALF - 0.0001 * k as f32);
            assert!((-HALF..HALF).contains(&x), "{x}");
        }
    }

    #[test]
    fn the_shortest_way_may_cross_the_seam() {
        assert_eq!(gap(HALF - 5.0, 7.0 - HALF), 12.0);
        assert_eq!(gap(7.0 - HALF, HALF - 5.0), -12.0);
        assert_eq!(gap(-100.0, 300.0), 400.0);
    }

    #[test]
    fn samples_agree_on_both_sides_of_the_seam() {
        let g = Grid::from_fn(256, wavy);
        for f in [Grid::sample, Grid::sample_cubic] {
            for k in -40..40 {
                let (d, z) = (k as f32 * 7.0, k as f32 * 31.0);
                assert!((f(&g, HALF + d, z) - f(&g, d - HALF, z)).abs() < 1e-3);
                assert!((f(&g, HALF + d, z) - wavy(HALF + d, z)).abs() < 0.3, "at {d}");
            }
            // Beyond the poles the last row goes on.
            assert_eq!(f(&g, 100.0, -DEPTH), f(&g, 100.0, -0.5 * DEPTH));
        }
    }

    #[test]
    fn slopes_and_blurs_cross_the_seam() {
        let g = Grid::from_fn(256, wavy);
        let run = |i: usize| g.gradient(i, 64)[0];
        let real = |x: f32| (wavy(x + 64.0, 0.0) - wavy(x - 64.0, 0.0)) / 128.0;
        assert!((run(0) - real(to_x(0, g.cell()))).abs() < 2e-3 && (run(255) - real(to_x(255, g.cell()))).abs() < 2e-3);
        let mut spot = Grid::new(64, 0.0);
        spot.v[16 * 64] = 9.0;
        let soft = spot.blurred(1);
        assert_eq!([soft.at(63, 16), soft.at(0, 16), soft.at(1, 16)], [1.0; 3]);
        assert!((spot.blurred(9).v.iter().sum::<f32>() - 9.0).abs() < 1e-3);
    }

    #[test]
    fn noise_closes_around_the_world() {
        for length in [9.0, 47.0, 260.0, 3000.0, 7000.0, 90_000.0] {
            for k in 0..200 {
                let z = k as f32 * 80.0 - 8000.0;
                let at = |x: f32| fbm(x, z, length, 4, 5);
                assert!((at(HALF - 0.004) - at(0.004 - HALF)).abs() < 0.02, "{length} m");
                assert!((at(HALF + 33.0) - at(33.0 - HALF)).abs() < 1e-4);
            }
        }
    }

    #[test]
    fn cells_wrap_and_clamp() {
        assert_eq!(cell_of(HALF, -DEPTH, 64), 0);
        assert_eq!(cell_of(-HALF - 1.0, -DEPTH, 64), 63);
        assert_eq!(cell_of(0.0, DEPTH, 64), 31 * 64 + 32);
    }
}
