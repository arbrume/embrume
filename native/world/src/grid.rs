//! Square grids of the world and coherent noise.

use rayon::prelude::*;

/// Side of the world, in meters. The world is centred on the origin, `x` east, `z` south.
pub const SIZE: f32 = 16_384.0;

/// `n` x `n` samples over the whole world, at the centers of `n` x `n` cells, row by row
/// from the north-west.
#[derive(Debug, Clone)]
pub struct Grid {
    pub n: usize,
    pub v: Vec<f32>,
}

impl Grid {
    pub fn new(n: usize, value: f32) -> Self {
        Self { n, v: vec![value; n * n] }
    }

    /// A grid filled by `f(x, z)` in meters.
    pub fn from_fn(n: usize, f: impl Fn(f32, f32) -> f32 + Sync) -> Self {
        let cell = SIZE / n as f32;
        let v = (0..n * n)
            .into_par_iter()
            .map(|k| f(to_world(k % n, cell), to_world(k / n, cell)))
            .collect();
        Self { n, v }
    }

    pub fn cell(&self) -> f32 {
        SIZE / self.n as f32
    }

    pub fn at(&self, i: usize, j: usize) -> f32 {
        self.v[j * self.n + i]
    }

    /// Value at a point in meters, bilinear between cell centers, clamped at the edges.
    pub fn sample(&self, x: f32, z: f32) -> f32 {
        let (i, fx) = self.locate(x);
        let (j, fz) = self.locate(z);
        let top = self.at(i, j) * (1.0 - fx) + self.at(i + 1, j) * fx;
        let bottom = self.at(i, j + 1) * (1.0 - fx) + self.at(i + 1, j + 1) * fx;
        top * (1.0 - fz) + bottom * fz
    }

    fn locate(&self, x: f32) -> (usize, f32) {
        let u = ((x + SIZE * 0.5) / self.cell() - 0.5).clamp(0.0, self.n as f32 - 1.001);
        (u as usize, u.fract())
    }

    /// Smooth (Catmull-Rom) interpolation, for upsampling heights without creases.
    pub fn sample_cubic(&self, x: f32, z: f32) -> f32 {
        let (i, fx) = self.locate(x);
        let (j, fz) = self.locate(z);
        let pick = |a: usize, d: isize| (a as isize + d).clamp(0, self.n as isize - 1) as usize;
        let row = |dj: isize| {
            let p = |di: isize| self.at(pick(i, di), pick(j, dj));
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
        let v = (0..n * n)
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
        let last = self.n - 1;
        let (w, e) = (i.saturating_sub(1), (i + 1).min(last));
        let (n, s) = (j.saturating_sub(1), (j + 1).min(last));
        let c = self.cell();
        [
            (self.at(e, j) - self.at(w, j)) / ((e - w) as f32 * c),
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
            for axis in [1, n] {
                to.par_iter_mut().enumerate().for_each(|(k, out)| {
                    let at = if axis == 1 { k % n } else { k / n };
                    let a = if at > 0 { from[k - axis] } else { from[k] };
                    let b = if at + 1 < n { from[k + axis] } else { from[k] };
                    *out = (a + from[k] + b) / 3.0;
                });
                std::mem::swap(&mut from, &mut to);
            }
        }
        Self { n, v: from }
    }
}

/// Center of cell `i` in meters.
pub fn to_world(i: usize, cell: f32) -> f32 {
    (i as f32 + 0.5) * cell - SIZE * 0.5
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

/// Gradient noise in about `[-1, 1]`, one feature per unit.
pub fn noise(x: f32, z: f32, seed: u32) -> f32 {
    let (ix, iz) = (x.floor(), z.floor());
    let (fx, fz) = (x - ix, z - iz);
    let corner = |dx: i32, dz: i32| {
        let angle = draw(ix as i32 + dx, iz as i32 + dz, seed) * std::f32::consts::TAU;
        angle.cos() * (fx - dx as f32) + angle.sin() * (fz - dz as f32)
    };
    let fade = |t: f32| t * t * t * (t * (t * 6.0 - 15.0) + 10.0);
    let (u, v) = (fade(fx), fade(fz));
    let top = corner(0, 0) * (1.0 - u) + corner(1, 0) * u;
    let bottom = corner(0, 1) * (1.0 - u) + corner(1, 1) * u;
    1.5 * (top * (1.0 - v) + bottom * v)
}

/// Sum of `octaves` of noise, each twice as fine and half as strong.
pub fn fbm(x: f32, z: f32, octaves: u32, seed: u32) -> f32 {
    let (mut sum, mut scale, mut weight) = (0.0, 1.0, 0.5);
    for o in 0..octaves {
        sum += weight * noise(x * scale, z * scale, seed.wrapping_add(o * 101));
        scale *= 2.03;
        weight *= 0.5;
    }
    sum
}

pub fn smoothstep(a: f32, b: f32, x: f32) -> f32 {
    let t = ((x - a) / (b - a)).clamp(0.0, 1.0);
    t * t * (3.0 - 2.0 * t)
}
