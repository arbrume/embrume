//! `coast WORLD SEED OUT`: cuts the cliffs of the first island into the heights of a finished
//! world, and writes `OUT` as that world with the new ones: a minute or two instead of a whole world.
//! The forest and the maps of the ground stay as they were.
use std::fs::File;
use std::io::BufWriter;
use std::path::PathBuf;
use std::time::Instant;

use embrume_world::cliffs::Shore;
use embrume_world::climate::Climate;
use embrume_world::crags::{Crags, SAND};
use embrume_world::grid::{DEPTH, Grid, WIDTH};
use embrume_world::pack::{CLIFFS, Meta, TILE, TILE_COUNT, TILES, read_trees};
use embrume_world::water;

fn main() -> Result<(), Box<dyn std::error::Error>> {
    let args: Vec<String> = std::env::args().skip(1).collect();
    let [world, seed, out] = args.as_slice() else { return Err("usage: coast WORLD SEED OUT".into()) };
    let (seed, out): (u32, _) = (seed.parse()?, PathBuf::from(out));
    std::fs::create_dir_all(&out)?;
    let bytes = std::fs::read(PathBuf::from(world).join("heights.bin"))?;
    let v: Vec<f32> = bytemuck::pod_collect_to_vec(&bytes);
    let mut h = Grid { n: (v.len() * 2).isqrt(), v };
    let start = Instant::now();
    let shore = Shore::choose(&h, seed)?.ok_or("no shore meets the swell")?;
    eprintln!("chosen {:.0?} {:.1?}", shore.middle, start.elapsed());
    shore.raise(&mut h);
    let climate = Climate::new(&h, seed);
    let mut water = water::shape(&mut h, &climate, seed);
    eprintln!("raised {:.1?}", start.elapsed());
    let cliffs = shore.cut(&mut h, &mut water)?;
    eprintln!("cut {:.1?}, first beach {:.1?}", start.elapsed(), cliffs.start);
    let crags = Crags::new(&cliffs, &h)?;
    crags.write(&mut BufWriter::new(File::create(out.join(CLIFFS))?))?;
    eprintln!("worked out {:.1?}: {} pieces", start.elapsed(), crags.pieces.len());
    for level in 0..=SAND {
        let of = || crags.pieces.iter().filter(move |p| p.level == level);
        if of().count() > 0 {
            eprintln!("  level {level}: {} pieces, {} triangles", of().count(), of().map(|p| p.triangles.len() / 3).sum::<usize>());
        }
    }
    let world = PathBuf::from(world);
    let (first, mut trees) = read_trees(&world.join("trees.bin"))?;
    for tile in 0..TILE_COUNT {
        for t in &mut trees[first[tile] as usize..first[tile + 1] as usize] {
            let at = |k: usize, v: u16| (k as f32 + f32::from(v) / 65536.0) * TILE;
            let (x, z) = (at(tile % TILES, t.x) - 0.5 * WIDTH, at(tile / TILES, t.z) - 0.5 * DEPTH);
            if !crags.takes_tree(x, z) || h.sample(x, z) < 0.5 {
                t.height = 0;
            }
        }
    }
    let mut bytes = bytemuck::cast_slice::<u32, u8>(&first).to_vec();
    bytes.extend_from_slice(bytemuck::cast_slice(&trees));
    std::fs::write(out.join("trees.bin"), bytes)?;
    std::fs::write(out.join("heights.bin"), bytemuck::cast_slice(&h.v))?;
    for same in ["ground.bin", "biome.bin", "canopy.bin"] {
        std::fs::copy(world.join(same), out.join(same))?;
    }
    let mut meta: Meta = serde_json::from_slice(&std::fs::read(world.join("world.json"))?)?;
    meta.start = cliffs.start;
    std::fs::write(out.join("world.json"), serde_json::to_vec(&meta)?)?;
    Ok(())
}
