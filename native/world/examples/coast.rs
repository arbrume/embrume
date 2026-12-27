//! `coast WORLD SEED OUT`: cuts the cliffs of the first island into the heights of a finished
//! world, and writes them as `OUT/heights.bin`: half a minute instead of a whole world.
use std::path::PathBuf;
use std::time::Instant;

use embrume_world::cliffs::Shore;
use embrume_world::climate::Climate;
use embrume_world::grid::Grid;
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
    let cliffs = shore.cut(&mut h, &mut water);
    eprintln!("cut {:.1?}, first beach {:.1?}", start.elapsed(), cliffs.start);
    std::fs::write(out.join("heights.bin"), bytemuck::cast_slice(&h.v))?;
    Ok(())
}
