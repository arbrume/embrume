//! `flora WORLD_DIR OUT_DIR`: grows the plants of the game from the trees of a world.
use std::path::{Path, PathBuf};
use std::time::Instant;

use arbrume_core::math::DetMath as _;
use arbrume_ecosystem::TreeInfo;
use arbrume_ecosystem::variants::{GroupSettings, arbrume_species, grouped_forest};
use arbrume_forest::Terrain;
use arbrume_forest::{LibrarySettings, VariantSpec, build_library};
use arbrume_lod::ImpostorOptions;
use embrume_world::flora::Packer;
use embrume_world::floor::{self, THINGS};
use embrume_world::grid::{SIZE, draw};
use embrume_world::pack::{TILE, TILES, read_trees};
use embrume_world::species::{PLANTS, SPECIES, UNDERGROWTH, ecosystem, write_species};

const USAGE: &str = "usage: flora WORLD_DIR OUT_DIR";

fn main() -> Result<(), Box<dyn std::error::Error>> {
    let mut args = std::env::args().skip(1).map(PathBuf::from);
    let (world, out) = (args.next().ok_or(USAGE)?, args.next().ok_or(USAGE)?);
    let start = Instant::now();
    let trees = sample(&world.join("trees.bin"))?;
    eprintln!("{} trees read {:.1?}", trees.len(), start.elapsed());
    let mut packer = Packer::new(&out)?;
    let kinds = out.join("species");
    std::fs::create_dir_all(&kinds)?;
    // One species at a time: a library holds every mesh of its variants in memory.
    for (s, plant) in PLANTS.iter().enumerate() {
        let of: Vec<TreeInfo> = trees.iter().filter(|t| t.s == s).map(|t| TreeInfo { s: 0, ..*t }).collect();
        if of.is_empty() {
            continue;
        }
        let mut data = ecosystem(&[s])?;
        data.plants[0].model = write_species(plant, &kinds)?;
        let half = SIZE * 0.5;
        let flat = Terrain::from_grid([-half, -half], [SIZE, SIZE], 2, 2, vec![0.0; 4])?;
        let grown = grouped_forest(&of, &data, &flat, &kinds, &settings(s as u64))?;
        for group in &grown.forest.library {
            packer.add(s, plant.key, group)?;
        }
        let heights: Vec<String> =
            grown.forest.library.iter().flat_map(|g| &g.variants).map(|v| format!("{:.1}", v.height)).collect();
        eprintln!("{:16} {} m, {:.1?}", plant.key, heights.join(" "), start.elapsed());
    }
    for (k, plant) in UNDERGROWTH.iter().enumerate() {
        let spec = VariantSpec {
            name: plant.key.to_owned(),
            species: arbrume_species(plant.model, Path::new(SPECIES))?,
            age: plant.age,
            count: 2,
            seed: 40 + k as u64,
        };
        let mut library = settings(0).library;
        library.quality = plant.quality;
        for group in build_library(&[spec], &library)? {
            packer.add(PLANTS.len() + k, plant.key, &group)?;
        }
        eprintln!("{:16} {:.1?}", plant.key, start.elapsed());
    }
    let species = |key: &str| {
        let plant = PLANTS.iter().find(|p| p.key == key).ok_or(format!("no tree {key}"))?;
        Ok(arbrume_species(plant.model, Path::new(SPECIES))?)
    };
    for thing in floor::make(&species)? {
        let kind = THINGS.iter().position(|k| *k == thing.key).ok_or("a thing without a kind")?;
        packer.thing(PLANTS.len() + UNDERGROWTH.len() + kind, &thing)?;
    }
    eprintln!("{:16} {:.1?}", "things", start.elapsed());
    let flora = packer.finish(&out)?;
    let triangles: Vec<usize> = flora.models.iter().map(|m| m.levels.iter().map(|l| l.triangles).max().unwrap_or(0)).collect();
    eprintln!("{} models, {} textures, {} triangles at the first level on average", flora.models.len(), flora.textures.len(), triangles.iter().sum::<usize>() / triangles.len().max(1));
    Ok(())
}

fn settings(seed: u64) -> GroupSettings {
    let mut library = LibrarySettings { quality: 0.6, textures: true, ..LibrarySettings::default() };
    library.lod.lod.levels = 6;
    library.lod.lod.triangle_ratio = 0.22;
    library.lod.wind = true;
    library.lod.impostor = Some(ImpostorOptions { frame_size: 256, supersampling: 2, ..ImpostorOptions::default() });
    GroupSettings { age_bands: 3, vigor_bands: 1, variants: 2, seed, library, ..GroupSettings::default() }
}

/// The trees of the world, the short ones thinned so that the bands of equal count that
/// `grouped_forest` cuts cover the whole range of heights.
fn sample(path: &Path) -> std::io::Result<Vec<TreeInfo>> {
    let (first, trees) = read_trees(path)?;
    let mut out = Vec::new();
    for tile in 0..TILES * TILES {
        for t in &trees[first[tile] as usize..first[tile + 1] as usize] {
            let at = |k: usize, v: u16| (k as f64 + f64::from(v) / 65536.0) * f64::from(TILE);
            let (x, y) = (at(tile % TILES, t.x), at(tile / TILES, t.z));
            let plant = &PLANTS[usize::from(t.species)];
            let h = f32::from(t.height) / 100.0;
            let (cx, cy) = ((x / 2.0) as i32, (y / 2.0) as i32);
            if draw(cx, cy, 0xf102) < (h / plant.height).powi(2) * 1.5 {
                out.push(TreeInfo {
                    s: usize::from(t.species),
                    h: f64::from(h),
                    cx,
                    cy,
                    x,
                    y,
                    c: 1.0,
                    age: f64::from(plant.age) * f64::from(h / plant.height).det_powf(1.5),
                    dbh: f64::from(plant.diameter(h)),
                });
            }
        }
    }
    Ok(out)
}
