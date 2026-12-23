//! `worldgen SEED OUT_DIR`: generates a world.
use std::path::PathBuf;
use std::time::Instant;

use rive_world::climate::{Biome, Climate, latitude, seasonality};
use rive_world::grid::{SIZE, to_world};
use rive_world::{image, terrain, water};

fn main() -> Result<(), Box<dyn std::error::Error>> {
    let mut args = std::env::args().skip(1);
    let seed: u32 = args.next().ok_or("usage: worldgen SEED OUT_DIR")?.parse()?;
    let out = PathBuf::from(args.next().ok_or("usage: worldgen SEED OUT_DIR")?);
    std::fs::create_dir_all(&out)?;
    let start = Instant::now();
    let mut h = terrain::terrain(&terrain::TerrainOptions { seed, summit: 960.0, land: 0.21, samples: 4096 });
    eprintln!("terrain {:.1?}", start.elapsed());
    let climate = Climate::new(&h, seed);
    let water = water::shape(&mut h, &climate, seed);
    let widest = water.streams.iter().flat_map(|s| &s.points).map(|p| p[3]).fold(0.0, f32::max);
    eprintln!("water {:.1?}: {} reaches, widest {widest:.1} m", start.elapsed(), water.streams.len());
    let small = h.reduced(4);
    let land: Vec<(f32, f32)> = (0..small.v.len()).filter(|k| small.v[*k] > 0.0).map(|k| { let [a, b] = small.gradient(k % small.n, k / small.n); (small.v[k], (a * a + b * b).sqrt().atan().to_degrees()) }).collect();
    let share = |f: &dyn Fn(&(f32, f32)) -> bool| 100 * land.iter().filter(|p| f(p)).count() / land.len();
    eprintln!("land {} %, under 50 m {} %, over 500 m {} %; slope under 8 deg {} %, over 30 deg {} %", 100 * land.len() / small.v.len(), share(&|p| p.0 < 50.0), share(&|p| p.0 > 500.0), share(&|p| p.1 < 8.0), share(&|p| p.1 > 30.0));
    let cell = small.cell();
    let biome = |k: usize| {
        let (x, z) = (to_world(k % small.n, cell), to_world(k / small.n, cell));
        let t = climate.temperature_at(z, small.v[k]);
        Biome::of_climate(t, t + seasonality(latitude(z)), climate.rain.sample(x, z))
    };
    let mut map = image::shaded(&small, |k| biome(k).color());
    for p in water.streams.iter().flat_map(|s| &s.points) {
        let at = |v: f32| (((v + SIZE * 0.5) / cell) as usize).min(small.n - 1);
        map[at(p[2]) * small.n + at(p[0])] = [70, 130, 200];
    }
    image::write_rgb(&out.join("biomes.png"), small.n, &map)?;
    let mut count = [0usize; 14];
    let mut total = 0;
    for k in (0..small.v.len()).filter(|k| small.v[*k] > 0.0) { count[biome(k) as usize] += 1; total += 1; }
    for b in Biome::ALL { eprint!("{b:?} {}%, ", 100 * count[b as usize] / total); }
    eprintln!();
    Ok(())
}
