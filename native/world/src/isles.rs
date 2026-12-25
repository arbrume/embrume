//! The islands of a finished world, by their size and climate.
use crate::climate::Biome;
use crate::grid::{DEPTH, WIDTH, gap};

/// Side of the cells the land is counted in, in meters.
const CELL: f32 = 64.0;
const N: usize = (WIDTH / CELL) as usize;
const ROWS: usize = (DEPTH / CELL) as usize;

/// The land closest to the middle of the nearest island other than that of `from`, among those of at
/// least `area` km²; one where `biome` is the most common comes before all others.
pub fn next(height: impl Fn(f32, f32) -> f32, biome_at: impl Fn(f32, f32) -> u8, from: [f32; 2], area: f32, biome: Biome) -> Option<[f32; 2]> {
    let place = |c: usize| [((c % N) as f32 + 0.5) * CELL - 0.5 * WIDTH, ((c / N) as f32 + 0.5) * CELL - 0.5 * DEPTH];
    let land: Vec<bool> = (0..N * ROWS).map(|c| height(place(c)[0], place(c)[1]) > 0.0).collect();
    let mut seen = vec![false; N * ROWS];
    let away = |p: [f32; 2]| gap(from[0], p[0]).hypot(p[1] - from[1]);
    let mut best: Option<((bool, f32), [f32; 2])> = None;
    for start in 0..N * ROWS {
        if !land[start] || seen[start] {
            continue;
        }
        let mut cells = vec![start];
        seen[start] = true;
        let mut next = 0;
        while next < cells.len() {
            let c = cells[next];
            next += 1;
            let (i, j) = (c % N, c / N);
            let mut beside = vec![j * N + (i + 1) % N, j * N + (i + N - 1) % N];
            if j > 0 {
                beside.push(c - N);
            }
            if j + 1 < ROWS {
                beside.push(c + N);
            }
            for b in beside {
                if land[b] && !seen[b] {
                    seen[b] = true;
                    cells.push(b);
                }
            }
        }
        let near = cells.iter().map(|c| away(place(*c))).fold(f32::MAX, f32::min);
        if (cells.len() as f32) * CELL * CELL < area * 1.0e6 || near < 2.0 * CELL {
            continue;
        }
        let mut counts = [0; 32];
        for c in &cells {
            let [x, z] = place(*c);
            counts[usize::from(biome_at(x, z)).min(31)] += 1;
        }
        let common = (0..32).max_by_key(|k| counts[*k]) == Some(biome as usize);
        let first = place(cells[0])[0];
        let sum = cells.iter().map(|c| place(*c)).fold([0.0, 0.0], |s, p| [s[0] + gap(first, p[0]), s[1] + p[1]]);
        let middle = [first + sum[0] / cells.len() as f32, sum[1] / cells.len() as f32];
        let to = |c: usize| gap(middle[0], place(c)[0]).hypot(place(c)[1] - middle[1]);
        let Some(land) = cells.iter().copied().min_by(|a, b| to(*a).total_cmp(&to(*b))) else { continue };
        if best.is_none_or(|(b, _)| (!common, near) < b) {
            best = Some(((!common, near), place(land)));
        }
    }
    best.map(|b| b.1)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn the_nearest_large_island_of_the_climate_is_found() {
        // The first island, a rock beside it, a warm island nearer than two cold ones, one over the seam.
        let isles = [([0.0, 0.0], 900.0, 5), ([2500.0, 0.0], 200.0, 3), ([-5000.0, 0.0], 1500.0, 8), ([9000.0, 0.0], 1500.0, 3), ([-15_500.0, 4000.0], 1500.0, 3)];
        let at = |x: f32, z: f32| isles.iter().find(|i| gap(i.0[0], x).hypot(z - i.0[1]) < i.1).map(|i| i.2);
        let height = |x: f32, z: f32| if at(x, z).is_some() { 5.0 } else { -5.0 };
        let biome = |x: f32, z: f32| at(x, z).unwrap_or(0);
        let [x, z] = next(height, biome, [100.0, 0.0], 2.0, Biome::Boreal).unwrap();
        assert!((x - 9000.0).hypot(z) < 100.0, "{x}, {z}");
        let [x, _] = next(height, biome, [100.0, 0.0], 2.0, Biome::Tundra).unwrap();
        assert!((x + 5000.0).abs() < 100.0, "{x}");
    }
}
