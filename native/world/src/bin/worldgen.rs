//! `worldgen SEED OUT_DIR`: generates a world, with maps to look at. `YEARS` in the
//! environment sets the age of the forests; with 0 it stops at the heights and the map of the biomes.
use std::fs::File;
use std::io::BufWriter;
use std::path::PathBuf;
use std::time::Instant;

use embrume_world::climate::{Biome, Climate};
use embrume_world::crags::Crags;
use embrume_world::forest::{self, Forests};
use embrume_world::grid::{DEPTH, Grid, WIDTH, cell_of, to_x, to_z};
use embrume_world::land::Land;
use embrume_world::species::PLANTS;
use embrume_world::water::Water;
use embrume_world::{image, pack, sites};

const USAGE: &str = "usage: worldgen SEED OUT_DIR";

fn main() -> Result<(), Box<dyn std::error::Error>> {
    let mut args = std::env::args().skip(1);
    let seed: u32 = args.next().ok_or(USAGE)?.parse()?;
    let out = PathBuf::from(args.next().ok_or(USAGE)?);
    std::fs::create_dir_all(&out)?;
    let start = Instant::now();
    let Land { heights, climate, water, cliffs, sites: places } = Land::new(seed)?;
    eprintln!("land {:.1?}", start.elapsed());
    for s in &places {
        eprintln!("site {} {} at {:.0?}, looks {:.2?}, landing {:.0?}, mark {:.0?}", s.id, s.form, s.place, s.toward, s.beach, s.mark);
    }
    let crags = cliffs.as_ref().map(|c| Crags::new(c, &heights)).transpose()?;
    if let Some(c) = &crags {
        c.write(&mut BufWriter::new(File::create(out.join(pack::CLIFFS))?))?;
        eprintln!("cliffs worked out {:.1?}", start.elapsed());
    }
    let small = heights.reduced(4);
    describe_land(&small);
    draw_biomes(&small, &climate, &water, &out)?;
    let years = std::env::var("YEARS").map_or(250, |y| y.parse().unwrap_or(250));
    if years == 0 {
        std::fs::write(out.join("heights.bin"), bytemuck::cast_slice(&heights.v))?;
        return Ok(());
    }
    let mut forests = forest::grow(&heights, &climate, &water, years, &mut |w, n| {
        eprintln!("  window {w}/{n} {:.1?}", start.elapsed());
    })?;
    sites::clear(&places, &mut forests.trees, &mut forests.light);
    if let Some(c) = &crags {
        forests.trees.retain(|t| c.takes_tree(t.x as f32 - 0.5 * WIDTH, t.y as f32 - 0.5 * DEPTH));
    }
    eprintln!("forest {:.1?}: {} trees, {} saplings", start.elapsed(), forests.trees.len(), forests.saplings.len());
    draw_species(&small, &forests, &out)?;
    pack::World { seed, heights: &heights, climate: &climate, water: &water, forests: &forests, sites: &places, start: cliffs.and_then(|c| c.start) }.write(&out)?;
    eprintln!("written {:.1?}", start.elapsed());
    Ok(())
}

fn describe_land(small: &Grid) {
    let land: Vec<(f32, f32)> = (0..small.v.len())
        .filter(|k| small.v[*k] > 0.0)
        .map(|k| {
            let [a, b] = small.gradient(k % small.n, k / small.n);
            (small.v[k], a.hypot(b).atan().to_degrees())
        })
        .collect();
    let share = |f: &dyn Fn(&(f32, f32)) -> bool| 100 * land.iter().filter(|p| f(p)).count() / land.len().max(1);
    eprintln!(
        "land {} %, under 50 m {} %, over 500 m {} %; slope under 8 degrees {} %, over 30 degrees {} %",
        100 * land.len() / small.v.len(),
        share(&|p| p.0 < 50.0),
        share(&|p| p.0 > 500.0),
        share(&|p| p.1 < 8.0),
        share(&|p| p.1 > 30.0)
    );
}

fn draw_biomes(small: &Grid, climate: &Climate, water: &Water, out: &std::path::Path) -> std::io::Result<()> {
    let cell = small.cell();
    let biome = |k: usize| {
        let (x, z) = (to_x(k % small.n, cell), to_z(k / small.n, cell));
        pack::biome_at(climate, x, z, small.v[k], water.wetness.sample(x, z), pack::slope(small, x, z))
    };
    let mut map = image::shaded(small, |k| biome(k).color());
    for p in water.streams.iter().flat_map(|s| &s.points) {
        map[cell_of(p[0], p[2], small.n)] = [70, 130, 200];
    }
    image::write_rgb(&out.join("biomes.png"), small.n, &map)?;
    let mut count = [0_usize; Biome::ALL.len()];
    (0..small.v.len()).filter(|k| small.v[*k] > 0.0).for_each(|k| count[biome(k) as usize] += 1);
    let total: usize = count.iter().sum();
    let shares: Vec<String> =
        Biome::ALL.iter().map(|b| format!("{b:?} {} %", 100 * count[*b as usize] / total.max(1))).collect();
    eprintln!("{}", shares.join(", "));
    Ok(())
}

fn draw_species(small: &Grid, forests: &Forests, out: &std::path::Path) -> std::io::Result<()> {
    let mut by = vec![(0_usize, 0.0_f64, 0.0_f64); PLANTS.len()];
    let mut seen = vec![[0.0_f32; 4]; small.v.len()];
    for t in &forests.trees {
        let e = &mut by[t.s];
        *e = (e.0 + 1, e.1 + t.h, e.2.max(t.h));
        let cell = f64::from(small.cell());
        let k = (t.y / cell) as usize * small.n + (t.x / cell) as usize;
        let color = image::hue(t.s as f32 / PLANTS.len() as f32);
        let weight = (t.h * t.h) as f32;
        (0..3).for_each(|c| seen[k][c] += color[c] * weight);
        seen[k][3] += weight;
    }
    for (p, e) in PLANTS.iter().zip(&by) {
        eprintln!("  {:16} {:8} mean {:5.1} m, tallest {:5.1} m", p.key, e.0, e.1 / e.0.max(1) as f64, e.2);
    }
    let bare = [0.8, 0.8, 0.78];
    let map = image::shaded(small, |k| {
        let s = seen[k];
        if s[3] > 0.0 { [s[0] / s[3], s[1] / s[3], s[2] / s[3]] } else { bare }
    });
    image::write_rgb(&out.join("species.png"), small.n, &map)
}
