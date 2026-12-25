//! The shapes of icebergs: tables with cliffs all around, and weathered peaks.
use std::f32::consts::TAU;

use crate::grid::{draw, smoothstep};
use crate::ice::{Berg, SHAPES};

/// Points around, and rings from the middle of the top to the lowest of the sides.
const AROUND: usize = 72;
const RINGS: usize = 30;

/// Corners of the triangles of a shape, for a berg one unit wide at the water and one unit
/// high: the game stretches it.
#[must_use]
pub fn mesh(shape: usize) -> Vec<[[f32; 3]; 3]> {
    let points: Vec<Vec<[f32; 3]>> = (0..=RINGS).map(|r| (0..AROUND).map(|a| point(shape, r, a)).collect()).collect();
    let mut out = Vec::new();
    for r in 0..RINGS {
        for a in 0..AROUND {
            let b = (a + 1) % AROUND;
            let (p, q, s, t) = (points[r][a], points[r][b], points[r + 1][a], points[r + 1][b]);
            if r > 0 {
                out.push([p, q, s]);
            }
            out.push([q, t, s]);
        }
    }
    out
}

/// Smooth random values around a berg and down its side, at about `n` features a turn.
fn rough(shape: usize, turn: f32, down: f32, n: i32, own: u32) -> f32 {
    let (u, v) = (turn * n as f32, down);
    let (i, j) = (u.floor(), v.floor());
    let fade = |t: f32| t * t * (3.0 - 2.0 * t);
    let (s, t) = (fade(u - i), fade(v - j));
    let at = |a: i32, b: i32| draw((i as i32 + a).rem_euclid(n) + 1000 * shape as i32, j as i32 + b, own);
    (at(0, 0) * (1.0 - s) + at(1, 0) * s) * (1.0 - t) + (at(0, 1) * (1.0 - s) + at(1, 1) * s) * t - 0.5
}

fn point(shape: usize, ring: usize, around: usize) -> [f32; 3] {
    let turn = around as f32 / AROUND as f32;
    let angle = turn * TAU;
    let edge = Berg::outline(shape, angle);
    let table = shape < SHAPES / 2;
    let dice = |k: u32| draw(shape as i32, k as i32, 1795);
    let share = ring as f32 / RINGS as f32;
    // The first part of the rings covers the top, the next one the sides, the last one the
    // foot under water, which is wider than what shows.
    let (out, height) = if table {
        if share < 0.4 {
            (0.95 * (share / 0.4).powf(0.8), 1.0 + 0.02 * rough(shape, turn, share * 9.0, 9, 1))
        } else if share < 0.8 {
            let t = (share - 0.4) / 0.4;
            // Slabs have fallen out of the side and left upright faces.
            let slab = 0.10 * rough(shape, turn, 1.5 * t, 17, 2).signum() * smoothstep(0.02, 0.2, t) + 0.08 * rough(shape, turn, 5.0 * t, 41, 3);
            (0.95 + 0.05 * t + 0.5 * slab, 1.0 - t)
        } else {
            let t = (share - 0.8) / 0.2;
            (1.0 + 0.10 * t, -0.9 * t)
        }
    } else if share < 0.8 {
        let t = share / 0.8;
        (t, 0.0)
    } else {
        let t = (share - 0.8) / 0.2;
        (1.0 + 0.14 * t, -0.9 * t)
    };
    let r = out * edge;
    let (x, z) = (angle.cos() * r, angle.sin() * r);
    let y = if table {
        // Tables lie a little aslant.
        height * (1.0 + if height > 0.0 { 0.10 * x * (dice(0) - 0.5) + 0.10 * z * (dice(1) - 0.5) } else { 0.0 })
    } else if height < 0.0 {
        height
    } else {
        // Two or three blades that lean on each other.
        let blade = |k: u32| {
            let (a, far) = (dice(10 * k) * TAU, 0.42 * dice(10 * k + 1));
            let (s, c) = (dice(10 * k + 2) * TAU).sin_cos();
            let (dx, dz) = (x - a.cos() * far, z - a.sin() * far);
            let (u, v) = ((dx * c + dz * s) / 0.62, (dz * c - dx * s) / 0.34);
            (0.55 + 0.45 * dice(10 * k + 3)) * (1.0 - (u.abs().powf(1.3) + v.abs().powf(1.1))).max(0.0)
        };
        let peak = blade(1).max(blade(2)).max(blade(3));
        let wall = 1.0 - smoothstep(0.90, 1.0, out);
        (0.12 + peak + 0.10 * rough(shape, turn, 6.0 * out, 23, 4) * out) * wall
    };
    [x, y, z]
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn bergs_are_closed_above_the_water_and_face_outwards() {
        for shape in 0..SHAPES {
            let all = mesh(shape);
            let high = all.iter().flatten().map(|p| p[1]).fold(0.0, f32::max);
            assert!((0.5..1.4).contains(&high), "{shape}: {high}");
            // The volume by the divergence theorem is positive when the faces look out.
            let volume: f32 = all
                .iter()
                .map(|[a, b, c]| {
                    let n = [b[1] * c[2] - b[2] * c[1], b[2] * c[0] - b[0] * c[2], b[0] * c[1] - b[1] * c[0]];
                    (a[0] * n[0] + a[1] * n[1] + a[2] * n[2]) / 6.0
                })
                .sum();
            assert!(volume.abs() > 0.5, "{shape}: {volume}");
            assert!(volume < 0.0, "clockwise, as Godot wants them: {shape}");
        }
    }
}
