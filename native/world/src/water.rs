//! Streams, valley floors and beaches.

use rayon::prelude::*;
use serde::Serialize;

use crate::climate::{Climate, humidity};
use crate::grid::{DEPTH, Grid, fbm, smoothstep, to_x, to_z, wrap};
use crate::terrain::{accumulate, drainage};

/// Mean flow from which a stream is drawn, in cubic meters per second.
const STREAM: f32 = 0.0035;
const SECONDS_PER_YEAR: f32 = 3.156e7;

/// One reach of a stream, from its source or a confluence to the sea or the next one.
#[derive(Debug, Clone, Serialize)]
pub struct Stream {
    /// `x`, water level, `z`, width, all in meters.
    pub points: Vec<[f32; 4]>,
}

/// Water on and in the ground.
pub struct Water {
    pub streams: Vec<Stream>,
    /// Topographic wetness index, about 3 on crests to 15 on valley floors, 4 096 columns.
    pub wetness: Grid,
}

/// Width of a stream, `w = a + b q^0.5` (hydraulic geometry of Leopold and Maddock): their
/// form, three times as wide, since the basins are squeezed with the map.
const WIDTH: [f32; 2] = [1.5, 24.0];

/// Bankfull width of a stream of mean flow `q`.
fn width(q: f32) -> f32 {
    WIDTH[0] + WIDTH[1] * q.sqrt()
}

fn depth(q: f32) -> f32 {
    0.25 + 0.9 * q.powf(0.4)
}

/// Cuts streams, valley floors and beaches into `h` and returns the streams.
pub fn shape(h: &mut Grid, climate: &Climate, seed: u32) -> Water {
    let coarse = h.reduced(h.n / 4096);
    let (n, cell, cells) = (coarse.n, coarse.cell(), coarse.v.len());
    let d = drainage(&coarse, 0.0);
    let runoff = |k: usize| {
        if coarse.v[k] <= 0.0 {
            return 0.0;
        }
        let (x, z) = (to_x(k % n, cell), to_z(k / n, cell));
        let (t, p) = (climate.temperature.sample(x, z), climate.rain.sample(x, z));
        // Budyko (1974): the share of the rain that the climate evaporates.
        let phi = 1.0 / humidity(t, p).max(0.05);
        let evaporated = (phi * (1.0 / phi).tanh() * (1.0 - (-phi).exp())).sqrt();
        p * 0.001 * (1.0 - evaporated).max(0.02) * cell * cell / SECONDS_PER_YEAR
    };
    let flow = accumulate(&d, runoff);
    let area = accumulate(&d, |_| cell * cell);
    let is_stream = |k: usize| flow[k] > STREAM && coarse.v[k] > 0.0;

    // Bed of every cell: that of the stream it drains to, and its height above it.
    let mut bed = coarse.v.clone();
    let mut size = vec![0.0_f32; cells];
    for &k in &d.order {
        let (k, r) = (k as usize, d.receiver[k as usize] as usize);
        if coarse.v[k] <= 0.0 {
            bed[k] = 0.0;
        } else if is_stream(k) {
            bed[k] = coarse.v[k].max(bed[r]);
            size[k] = flow[k];
        } else if r != k {
            bed[k] = bed[r];
            size[k] = size[r];
        }
    }
    let bed = Grid { n, v: bed }.blurred(3);
    let size = Grid { n, v: size }.blurred(3);
    let relief = Grid { n, v: coarse.v.clone() };
    flatten(h, &bed, &size, &relief, seed);

    let streams = trace(&d.order, &d.receiver, &flow, &coarse, h);
    carve(h, &streams);
    let wetness = Grid {
        n,
        v: (0..cells)
            .into_par_iter()
            .map(|k| {
                let [gx, gz] = coarse.gradient(k % n, k / n);
                (area[k] / cell / (gx * gx + gz * gz).sqrt().max(0.004)).ln()
            })
            .collect::<Vec<_>>(),
    }
    .blurred(1);
    Water { streams, wetness }
}

/// Lays sediment on the valley floors and beaches along gentle shores.
fn flatten(h: &mut Grid, bed: &Grid, size: &Grid, relief: &Grid, seed: u32) {
    let (n, cell) = (h.n, h.cell());
    // Open shores are cut into cliffs, sheltered ones keep their sand.
    let sea = relief.reduced(8).map(|v| f32::from(v < 0.0)).blurred(40);
    h.v.par_iter_mut().enumerate().for_each(|(k, y)| {
        let (x, z) = (to_x(k % n, cell), to_z(k / n, cell));
        let q = size.sample(x, z);
        if *y > 0.0 && q > 0.0 {
            let floor = 3.0 + 22.0 * q.powf(0.45);
            let b = bed.sample(x, z);
            let above = *y - b;
            if above > 0.0 && above < floor {
                *y = b + above * above / floor;
            }
        }
        let open = sea.sample(x, z) + 0.35 * fbm(x, z, 700.0, 3, seed ^ 51);
        let reach = 7.0 * (1.0 - smoothstep(0.45, 0.8, open));
        if reach > 0.1 && y.abs() < reach {
            *y *= 0.12 + 0.88 * (y.abs() / reach);
        }
    });
}

/// Follows the streams from their sources down.
fn trace(order: &[u32], receiver: &[u32], flow: &[f32], coarse: &Grid, h: &Grid) -> Vec<Stream> {
    let (n, cell) = (coarse.n, coarse.cell());
    let is_stream = |k: usize| flow[k] > STREAM && coarse.v[k] > 0.0;
    let mut feeders = vec![0u8; coarse.v.len()];
    for k in (0..coarse.v.len()).filter(|k| is_stream(*k)) {
        let r = receiver[k] as usize;
        feeders[r] = feeders[r].saturating_add(u8::from(r != k));
    }
    let mut streams = Vec::new();
    for &start in order.iter().rev() {
        let start = start as usize;
        if !is_stream(start) || feeders[start] == 1 {
            continue;
        }
        let mut cells = vec![start];
        let mut k = start;
        loop {
            let r = receiver[k] as usize;
            if r == k {
                break;
            }
            cells.push(r);
            k = r;
            if !is_stream(k) || feeders[k] > 1 {
                break;
            }
        }
        if cells.len() > 3 {
            streams.push(smooth(&cells, flow, n, cell, h));
        }
    }
    streams
}

/// The cells of a reach as a smooth line whose water never flows up. A line that crosses the
/// seam goes on beyond it, instead of coming back around the world.
fn smooth(cells: &[usize], flow: &[f32], n: usize, cell: f32, h: &Grid) -> Stream {
    let from = to_x(cells[0] % n, cell);
    let mut line: Vec<[f32; 2]> = cells.iter().map(|k| [from + wrap(to_x(k % n, cell) - from), to_z(k / n, cell)]).collect();
    for _ in 0..4 {
        let old = line.clone();
        for i in 1..line.len() - 1 {
            line[i] = std::array::from_fn(|a| 0.25 * old[i - 1][a] + 0.5 * old[i][a] + 0.25 * old[i + 1][a]);
        }
    }
    let mut level = f32::INFINITY;
    let points = line
        .iter()
        .zip(cells)
        .map(|(p, k)| {
            let q = flow[*k].max(STREAM);
            // The water stands under its banks.
            level = level.min(h.sample(p[0], p[1]) - 0.35).max(-0.3);
            [p[0], level, p[1], width(q)]
        })
        .collect();
    Stream { points }
}

/// Digs the channels.
fn carve(h: &mut Grid, streams: &[Stream]) {
    let (n, cell) = (h.n, h.cell());
    for pair in streams.iter().flat_map(|s| s.points.windows(2)) {
        let (a, b) = (pair[0], pair[1]);
        let run = (b[0] - a[0]).hypot(b[2] - a[2]);
        let steps = (run / 2.0).ceil().max(1.0) as usize;
        for s in 0..=steps {
            let t = s as f32 / steps as f32;
            let p: [f32; 4] = std::array::from_fn(|c| a[c] + (b[c] - a[c]) * t);
            let q = ((p[3] - WIDTH[0]) / WIDTH[1]).powi(2);
            let (half, bank) = (p[3] * 0.5 + 1.0, p[3] * 0.5 + 9.0);
            let (ci, cj) = (p[0] / cell - 0.5 + n as f32 * 0.5, (p[2] + DEPTH * 0.5) / cell - 0.5);
            let r = (bank / cell).ceil() as i32;
            for dj in -r..=r {
                for di in -r..=r {
                    let (i, j) = (ci.round() as i32 + di, cj.round() as i32 + dj);
                    if j < 0 || j >= n as i32 / 2 {
                        continue;
                    }
                    let away = ((i as f32 - ci) * cell).hypot((j as f32 - cj) * cell);
                    let limit = p[1] - depth(q) + 5.0 * smoothstep(half, bank, away) + if away > bank { 1.0e6 } else { 0.0 };
                    let y = &mut h.v[j as usize * n + i.rem_euclid(n as i32) as usize];
                    *y = y.min(limit);
                }
            }
        }
    }
}
