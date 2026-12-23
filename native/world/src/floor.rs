//! The things that are no plants: rocks, stumps, fallen trunks and mushrooms, made
//! by Arbrume. Sizes and shares are chosen by eye.
use std::error::Error;

use arbrume_core::species::Species;
use arbrume_floor::{Cut, Floor, LogParams, MushroomKind, MushroomParams, RockKind, RockParams, StumpParams};
use arbrume_gen::LodMesh;

/// Keys of the kinds of things in `flora.json`, each with a few models.
pub const THINGS: &[&str] = &[
    "boulder", "block", "slab", "cobble", "stump", "stump_conifer", "log", "log_conifer", "log_birch",
    "bolete", "fly_agaric", "chanterelle", "bonnet", "cep",
];
/// Kinds that are fallen trunks, and the first of the mushrooms, in `THINGS`.
pub const LOGS: std::ops::Range<usize> = 6..9;
pub const MUSHROOMS: usize = 9;

/// One model of a thing.
pub struct Made {
    pub key: &'static str,
    pub levels: Vec<LodMesh>,
    /// Height above the ground, radius of what stops a walker, and half the length.
    pub height: f32,
    pub radius: f32,
    pub half: f32,
}

/// Smallest and largest coordinates of a level above the ground.
fn bounds(level: &LodMesh) -> [[f32; 3]; 2] {
    let points = level.mesh.parts.iter().flat_map(|p| &p.buffers.positions).filter(|p| p[1] > 0.0);
    points.fold([[f32::MAX; 3], [f32::MIN; 3]], |[low, high], p| {
        [std::array::from_fn(|k| low[k].min(p[k])), std::array::from_fn(|k| high[k].max(p[k]))]
    })
}

fn made(key: &'static str, levels: Vec<LodMesh>, radius: Option<f32>) -> Made {
    let [low, high] = levels.first().map_or([[0.0; 3]; 2], bounds);
    let half = [0, 2].map(|k| 0.5 * (high[k] - low[k]));
    Made { key, levels, height: high[1], radius: radius.unwrap_or(0.5 * (half[0] + half[1])), half: half[0].max(half[1]) }
}

fn rocks(floor: &Floor) -> Result<Vec<Made>, Box<dyn Error>> {
    let kinds = [
        ("boulder", RockKind::Boulder, &[0.7_f32, 1.2, 1.9, 3.0][..]),
        ("block", RockKind::Block, &[0.6, 1.1, 1.8, 2.7]),
        ("slab", RockKind::Slab, &[0.9, 1.6, 2.8]),
        ("cobble", RockKind::Cobble, &[0.25, 0.4]),
    ];
    let mut out = Vec::new();
    for (key, kind, sizes) in kinds {
        for (k, size) in sizes.iter().enumerate() {
            let moss = if key == "cobble" { 0.1 } else { [0.55, 0.35, 0.65, 0.45][k % 4] };
            let params = RockParams { kind, size: *size, moss, lichen: 0.5, seed: 11 + k as u64, ..RockParams::default() };
            out.push(made(key, floor.rock_with(&params, &params.levels().meshes_only())?, None));
        }
    }
    Ok(out)
}

fn stumps(floor: &Floor, species: &dyn Fn(&str) -> Result<Species, Box<dyn Error>>) -> Result<Vec<Made>, Box<dyn Error>> {
    // Key, tree, radius, height, cut, decay, moss and mushrooms.
    let list = [
        ("stump", "oak", 0.36, 0.45, Cut::Sawn, 0.4, 0.5, 0.6),
        ("stump", "beech", 0.30, 1.1, Cut::Snapped, 0.65, 0.6, 1.0),
        ("stump", "beech", 0.24, 0.35, Cut::Sawn, 0.75, 0.75, 0.8),
        ("stump_conifer", "norway_spruce", 0.26, 0.4, Cut::Sawn, 0.35, 0.45, 0.0),
        ("stump_conifer", "scots_pine", 0.22, 1.3, Cut::Snapped, 0.6, 0.45, 0.5),
        ("stump_conifer", "norway_spruce", 0.32, 0.5, Cut::Snapped, 0.85, 0.8, 0.9),
    ];
    let mut out = Vec::new();
    for (k, (key, tree, radius, height, top, decay, moss, fungi)) in list.into_iter().enumerate() {
        let params = StumpParams { radius, height, top, decay, moss, fungi, seed: 21 + k as u64, ..StumpParams::default() };
        let levels = floor.stump_with(&species(tree)?, &params, &params.levels().meshes_only())?;
        out.push(made(key, levels, Some(1.25 * radius)));
    }
    Ok(out)
}

fn logs(floor: &Floor, species: &dyn Fn(&str) -> Result<Species, Box<dyn Error>>) -> Result<Vec<Made>, Box<dyn Error>> {
    // Key, tree, radius, length, whether its roots came out with it, decay, moss and mushrooms.
    let list = [
        ("log", "beech", 0.30, 8.0, true, 0.3, 0.45, 0.6),
        ("log", "oak", 0.26, 5.0, false, 0.55, 0.65, 0.8),
        ("log", "beech", 0.19, 4.0, false, 0.85, 0.85, 1.0),
        ("log_conifer", "norway_spruce", 0.24, 9.0, true, 0.3, 0.4, 0.0),
        ("log_conifer", "scots_pine", 0.20, 6.0, false, 0.5, 0.45, 0.5),
        ("log_conifer", "norway_spruce", 0.25, 5.0, false, 0.85, 0.85, 0.9),
        ("log_birch", "silver_birch", 0.13, 5.5, false, 0.4, 0.3, 0.8),
        ("log_birch", "silver_birch", 0.11, 3.5, false, 0.75, 0.5, 1.0),
    ];
    let mut out = Vec::new();
    for (k, (key, tree, radius, length, root_plate, decay, moss, fungi)) in list.into_iter().enumerate() {
        let params = LogParams { radius, length, root_plate, decay, moss, fungi, seed: 31 + k as u64, ..LogParams::default() };
        let levels = floor.log_with(&species(tree)?, &params, &params.levels().meshes_only())?;
        let mut log = made(key, levels, Some(radius));
        (log.height, log.half) = (1.8 * radius, 0.5 * length);
        out.push(log);
    }
    Ok(out)
}

/// Groups of mushrooms on the ground, and the single one that is picked up.
fn mushrooms(floor: &Floor) -> Result<Vec<Made>, Box<dyn Error>> {
    let list = [
        ("bolete", MushroomKind::Bolete, None, 2),
        ("fly_agaric", MushroomKind::FlyAgaric, None, 3),
        ("chanterelle", MushroomKind::Chanterelle, None, 2),
        ("bonnet", MushroomKind::Bonnet, None, 2),
        ("cep", MushroomKind::Bolete, Some(1), 1),
    ];
    let mut out = Vec::new();
    for (key, kind, count, models) in list {
        for k in 0..models {
            let params = MushroomParams { kind, count, seed: 51 + k, ..MushroomParams::default() };
            out.push(made(key, floor.mushrooms_with(&params, &params.levels().meshes_only())?, None));
        }
    }
    Ok(out)
}

/// Every model of every thing; `species` gives the species of a tree by its key.
///
/// # Errors
/// Those of Arbrume and of `species`.
pub fn make(species: &dyn Fn(&str) -> Result<Species, Box<dyn Error>>) -> Result<Vec<Made>, Box<dyn Error>> {
    let floor = Floor::new();
    let mut out = rocks(&floor)?;
    out.extend(stumps(&floor, species)?);
    out.extend(logs(&floor, species)?);
    out.extend(mushrooms(&floor)?);
    Ok(out)
}
