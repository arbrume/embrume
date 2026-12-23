//! Tileable noises of the sky and of the sea, made once at the start.
use rayon::prelude::*;

use crate::grid::hash;

/// Side of the cloud noise, in texels.
pub const CLOUD: usize = 96;
/// Side of the ripple texture, in texels.
pub const RIPPLES: usize = 512;

fn random(x: i32, y: i32, z: i32, seed: u32) -> f32 {
    hash(x, y, seed ^ (z as u32).wrapping_mul(0x9e37_79b9)) as f32 / u32::MAX as f32
}

/// Worley noise of `n` cells per side: 1 at the points, 0 far from them.
fn cells(p: [f32; 3], n: i32, seed: u32) -> f32 {
    let q = p.map(|v| v * n as f32);
    let base = q.map(|v| v.floor() as i32);
    let mut best = 9.0_f32;
    for k in 0..27 {
        let c = [base[0] + k % 3 - 1, base[1] + k / 3 % 3 - 1, base[2] + k / 9 - 1];
        let w = c.map(|v| v.rem_euclid(n));
        let d: f32 = (0..3).map(|a| c[a] as f32 + random(w[0], w[1], w[2], seed + a as u32) - q[a]).map(|v| v * v).sum();
        best = best.min(d);
    }
    (1.0 - best.sqrt()).max(0.0)
}

/// Value noise of `n` cells per side.
fn smooth(p: [f32; 3], n: i32, seed: u32) -> f32 {
    let q = p.map(|v| v * n as f32);
    let base = q.map(|v| v.floor() as i32);
    let f: [f32; 3] = std::array::from_fn(|a| {
        let t = q[a] - base[a] as f32;
        t * t * (3.0 - 2.0 * t)
    });
    (0..8)
        .map(|k| {
            let o = [k & 1, k >> 1 & 1, k >> 2];
            let w: f32 = (0..3).map(|a| if o[a] == 1 { f[a] } else { 1.0 - f[a] }).product();
            let c: [i32; 3] = std::array::from_fn(|a| (base[a] + o[a]).rem_euclid(n));
            w * random(c[0], c[1], c[2], seed)
        })
        .sum()
}

/// Two channels per texel, slice by slice: billows (Perlin-Worley, Schneider 2015) and
/// finer curls.
#[must_use]
pub fn clouds() -> Vec<[u8; 2]> {
    (0..CLOUD * CLOUD * CLOUD)
        .into_par_iter()
        .map(|k| {
            let at = |v: usize| (v as f32 + 0.5) / CLOUD as f32;
            let p = [at(k % CLOUD), at(k / CLOUD % CLOUD), at(k / CLOUD / CLOUD)];
            let soft = 0.55 * smooth(p, 5, 1) + 0.3 * smooth(p, 10, 2) + 0.15 * smooth(p, 20, 3);
            let round = 0.6 * cells(p, 5, 4) + 0.28 * cells(p, 11, 5) + 0.12 * cells(p, 21, 6);
            let billow = (soft * 0.55 + round * 0.85).clamp(0.0, 1.0);
            let curl = 0.55 * cells(p, 9, 7) + 0.3 * cells(p, 18, 8) + 0.15 * cells(p, 32, 9);
            [billow, (curl * 1.5).clamp(0.0, 1.0)].map(|v| (v * 255.0) as u8)
        })
        .collect()
}

/// Normals of a small choppy sea, as RGB: a sum of sines that repeat over the tile.
#[must_use]
pub fn ripples() -> Vec<[u8; 3]> {
    let waves: Vec<[f32; 4]> = (0..56)
        .map(|n| {
            let r = |c: i32| random(n, c, 0, 77);
            let k = 3.0 * 11.0_f32.powf(r(0));
            let turn = (r(1) - 0.5) * 2.6;
            let (kx, kz) = ((k * turn.cos()).round(), (k * turn.sin()).round());
            [kx, kz, 1.0 / kx.hypot(kz).max(1.0).powf(0.75), r(2) * std::f32::consts::TAU]
        })
        .collect();
    (0..RIPPLES * RIPPLES)
        .into_par_iter()
        .map(|k| {
            let at = |v: usize| v as f32 / RIPPLES as f32 * std::f32::consts::TAU;
            let (x, z) = (at(k % RIPPLES), at(k / RIPPLES));
            let mut s = [0.0_f32; 2];
            for w in &waves {
                let c = (w[0] * x + w[1] * z + w[3]).cos() * w[2];
                let l = w[0].hypot(w[1]).max(1.0);
                s = [s[0] + c * w[0] / l, s[1] + c * w[1] / l];
            }
            let v = [s[0] * 0.55, s[1] * 0.55, 1.0_f32];
            let l = v.iter().map(|c| c * c).sum::<f32>().sqrt();
            v.map(|c| ((c / l * 0.5 + 0.5) * 255.0) as u8)
        })
        .collect()
}
