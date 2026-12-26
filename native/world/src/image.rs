//! PNG previews of the maps.

use std::fs::File;
use std::io::BufWriter;
use std::path::Path;

use rayon::prelude::*;

use crate::grid::Grid;

/// Writes RGB pixels in rows of `n`.
pub fn write_rgb(path: &Path, n: usize, pixels: &[[u8; 3]]) -> std::io::Result<()> {
    let mut encoder = png::Encoder::new(BufWriter::new(File::create(path)?), n as u32, (pixels.len() / n) as u32);
    encoder.set_color(png::ColorType::Rgb);
    let mut writer = encoder.write_header()?;
    writer.write_image_data(pixels.as_flattened())?;
    Ok(())
}

/// Light of a sun in the north-west on the relief.
pub fn hillshade(h: &Grid, i: usize, j: usize) -> f32 {
    let [gx, gz] = h.gradient(i, j);
    let up = 1.0 / (1.0 + gx * gx + gz * gz).sqrt();
    ((gx * 0.5 + gz * 0.5 + 0.7) * up).clamp(0.0, 1.0)
}

/// A shaded map; `ground(k)` is the land colour of cell `k` of `h`, in `[0, 1]`.
pub fn shaded(h: &Grid, ground: impl Fn(usize) -> [f32; 3] + Sync) -> Vec<[u8; 3]> {
    let n = h.n;
    (0..h.v.len())
        .into_par_iter()
        .map(|k| {
            let y = h.v[k];
            let c = if y <= 0.0 {
                let d = (-y / 120.0).clamp(0.0, 1.0).powf(0.45);
                [0.30 - 0.27 * d, 0.62 - 0.46 * d, 0.66 - 0.33 * d]
            } else {
                let s = 0.35 + 0.85 * hillshade(h, k % n, k / n);
                ground(k).map(|c| c * s)
            };
            c.map(|v| (v.clamp(0.0, 1.0) * 255.0) as u8)
        })
        .collect()
}

/// A saturated colour for each `t` in `[0, 1)`.
pub fn hue(t: f32) -> [f32; 3] {
    let k = |o: f32| ((t * 6.0 + o).rem_euclid(6.0) - 3.0).abs() - 1.0;
    [k(0.0), k(4.0), k(2.0)].map(|v| 0.15 + 0.8 * v.clamp(0.0, 1.0))
}
