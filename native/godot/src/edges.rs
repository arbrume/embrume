//! Edges of the woods. The simulation grows a wood as tall at its rim as at its heart; here
//! the rim gets shrubs, lower trees and gaps, and the wind of the sea keeps shores low.
//!
//! Trees change in memory only, in their places: an index still names the same tree. Every
//! distance and share is chosen by eye.
use embrume_world::grid::{DEPTH, Grid, WIDTH, cell_of, draw, fbm, to_x, to_z};
use embrume_world::pack::{MAP_CELLS, MAPS, TILE, TILE_COUNT, TILES, Tree};
use embrume_world::species::PLANTS;
use rayon::prelude::*;

/// Side of the cells of the maps, in meters.
const CELL: f32 = WIDTH / MAPS as f32;
/// Plants from this height up make a wood, in meters.
const TALL: f32 = 5.0;
/// Width of the rim where the trees are lower.
const RIM: f32 = 42.0;
/// A wood has a heart this far from its rim; copses and open woods without one stay as they are.
const HEART: f32 = 40.0;
/// Reach of the salt wind behind the shore.
const SALT: f32 = 130.0;

fn smoothstep(a: f32, b: f32, v: f32) -> f32 {
    let t = ((v - a) / (b - a)).clamp(0.0, 1.0);
    t * t * (3.0 - 2.0 * t)
}

/// Distance of every cell to the closest one where `is`, in meters, by two chamfer
/// passes. It does not look across the seam, where there is no land.
fn distance(is: impl Fn(usize) -> bool) -> Grid {
    let (n, rows, cells) = (MAPS, MAPS / 2, MAP_CELLS);
    let mut v: Vec<f32> = (0..cells).map(|k| if is(k) { 0.0 } else { 1.0e6 }).collect();
    for back in [false, true] {
        for step in 0..cells {
            let k = if back { cells - 1 - step } else { step };
            let (i, j) = if back { (n - 1 - k % n, rows - 1 - k / n) } else { (k % n, k / n) };
            let to = |cells: usize| if back { k + cells } else { k - cells };
            let mut best = v[k];
            if i > 0 {
                best = best.min(v[to(1)] + CELL);
            }
            if j > 0 {
                best = best.min(v[to(n)] + CELL);
                if i > 0 {
                    best = best.min(v[to(n + 1)] + CELL * 1.414);
                }
                if i + 1 < n {
                    best = best.min(v[to(n - 1)] + CELL * 1.414);
                }
            }
            v[k] = best;
        }
    }
    Grid { n, v }
}

/// The shrubs that close the rim of a wood, by mean temperature and moisture.
fn mantle(temperature: f32, moisture: f32) -> &'static [&'static str] {
    match temperature {
        t if t < 6.0 => &["grey_willow", "juniper", "downy_birch"],
        t if t < 16.0 && moisture > 0.3 => &["hazel", "hazel", "silver_birch", "juniper"],
        t if t < 16.0 => &["juniper", "silver_birch"],
        t if t < 22.5 => &["mastic", "mastic", "juniper"],
        _ => &["cecropia", "mastic"],
    }
}

/// What the rim makes of a tree `inside` meters from the open and `inland` from the sea.
fn rimmed(t: &mut Tree, [x, z]: [f32; 2], [inside, inland]: [f32; 2], [temperature, moisture]: [f32; 2]) {
    let dice = |c: u32| draw((x * 50.0) as i32, (z * 50.0) as i32, c);
    // The line of the rim wanders, in bays some tens of meters wide.
    let depth = inside + 22.0 * fbm(x, z, 47.0, 2, 811);
    let rim = smoothstep(-4.0, RIM, depth);
    let bare = 0.75 * (1.0 - smoothstep(0.0, 0.5, rim)) + 0.25 * (1.0 - rim);
    if dice(812) < bare * smoothstep(-0.3, 0.25, fbm(x, z, 21.0, 2, 813)) {
        t.height = 0;
        return;
    }
    if dice(814) < 0.8 * (1.0 - smoothstep(0.05, 0.55, rim)) {
        let list = mantle(temperature, moisture);
        let key = list[(dice(815) * list.len() as f32) as usize];
        if let Some(s) = PLANTS.iter().position(|p| p.key == key) {
            t.species = s as u8;
            t.height = ((1.6 + 3.4 * dice(816)) * 100.0) as u16;
            return;
        }
    }
    let salt = 0.55 + 0.45 * smoothstep(0.0, SALT, inland + 20.0 * fbm(x, z, 60.0, 2, 817));
    // Old trees stand above their neighbours by groups.
    let groups = 0.9 + 0.22 * fbm(x, z, 35.0, 2, 818) + 0.2 * (dice(819) - 0.5);
    let share = (0.24 + 0.76 * rim) * salt * groups;
    t.height = (f32::from(t.height) * share.min(1.0)).max(150.0) as u16;
}

/// Softens the edges of the woods, in the order of `trees`.
pub fn soften(trees: &mut [Tree], first: &[u32], heights: &Grid, ground: &[[u8; 4]]) {
    let mut tall = vec![false; MAP_CELLS];
    for tile in 0..TILE_COUNT {
        for t in trees[first[tile] as usize..first[tile + 1] as usize].iter().filter(|t| f32::from(t.height) > TALL * 100.0) {
            let at = |k: usize, v: u16| ((k as f32 + f32::from(v) / 65536.0) * TILE / CELL) as usize;
            tall[at(tile / TILES, t.z).min(MAPS / 2 - 1) * MAPS + at(tile % TILES, t.x).min(MAPS - 1)] = true;
        }
    }
    let around = |k: usize| {
        let (i, j) = (k % MAPS, k / MAPS);
        (j.saturating_sub(1)..=(j + 1).min(MAPS / 2 - 1)).any(|b| (i.saturating_sub(1)..=(i + 1).min(MAPS - 1)).any(|a| tall[b * MAPS + a]))
    };
    let sea: Vec<bool> = (0..MAP_CELLS).into_par_iter().map(|k| heights.sample(to_x(k % MAPS, CELL), to_z(k / MAPS, CELL)) < 0.3).collect();
    let (open, inland) = rayon::join(|| distance(|k| !around(k)), || distance(|k| sea[k]));
    let heart = distance(|k| open.v[k] > HEART);
    let mut rest = trees;
    let mut tiles = Vec::with_capacity(TILE_COUNT);
    for tile in 0..TILE_COUNT {
        let (own, after) = rest.split_at_mut((first[tile + 1] - first[tile]) as usize);
        tiles.push((tile, own));
        rest = after;
    }
    tiles.into_par_iter().for_each(|(tile, own)| {
        for t in own.iter_mut().filter(|t| f32::from(t.height) > TALL * 100.0) {
            let at = |k: usize, v: u16| (k as f32 + f32::from(v) / 65536.0) * TILE;
            let (x, z) = (at(tile % TILES, t.x) - WIDTH * 0.5, at(tile / TILES, t.z) - DEPTH * 0.5);
            let shore = inland.sample(x, z);
            if heart.sample(x, z) > HEART + 30.0 || (open.sample(x, z) > RIM + 24.0 && shore > SALT + 24.0) {
                continue;
            }
            let g = ground[cell_of(x, z, MAPS)].map(|v| f32::from(v) / 255.0);
            // An open cell has no tall tree in the cells about it either.
            rimmed(t, [x, z], [open.sample(x, z) - 1.5 * CELL, shore], [-15.0 + 45.0 * g[0], g[1]]);
        }
    });
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn a_wood_slopes_down_to_its_rim_and_keeps_its_heart() {
        // A wood of 25 m, 512 m wide, in the middle of the map; its west side is by the sea.
        let (mut trees, mut first) = (Vec::new(), vec![0_u32]);
        for tile in 0..TILE_COUNT {
            if (63..65).contains(&(tile % TILES)) && (31..33).contains(&(tile / TILES)) {
                for k in 0..64_u32 * 64 {
                    let at = |c: u32| ((c * 1024) + 512) as u16;
                    trees.push(Tree { x: at(k % 64), z: at(k / 64), height: 2500, species: 6, seed: 0 });
                }
            }
            first.push(trees.len() as u32);
        }
        let heights = Grid::from_fn(512, |x, _| if x < -300.0 { -5.0 } else { 10.0 });
        let before = trees.clone();
        soften(&mut trees, &first, &heights, &vec![[150, 128, 0, 0]; MAP_CELLS]);
        let mean = |low: f32, high: f32| {
            let mut all = Vec::new();
            for tile in 0..TILE_COUNT {
                for t in &trees[first[tile] as usize..first[tile + 1] as usize] {
                    let x = (((tile % TILES) as f32 + f32::from(t.x) / 65536.0) * TILE - WIDTH * 0.5).abs();
                    let z = (((tile / TILES) as f32 + f32::from(t.z) / 65536.0) * TILE - DEPTH * 0.5).abs();
                    let inside = 256.0 - x.max(z);
                    if inside > low && inside < high {
                        all.push(f32::from(t.height) * 0.01);
                    }
                }
            }
            all.iter().sum::<f32>() / all.len() as f32
        };
        assert!(mean(0.0, 12.0) < 8.0, "rim {}", mean(0.0, 12.0));
        assert!(mean(0.0, 12.0) < mean(20.0, 32.0) && mean(20.0, 32.0) < mean(45.0, 60.0));
        assert!((mean(180.0, 256.0) - 25.0).abs() < 0.01, "heart {}", mean(180.0, 256.0));
        assert!(trees.iter().zip(&before).all(|(a, b)| (a.x, a.z) == (b.x, b.z)));
    }
}
