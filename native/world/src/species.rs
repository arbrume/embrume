//! The trees and shrubs of the archipelago: real species, their niches and the Arbrume
//! preset each is grown with.
//!
//! Heights, ages and diameters are those of large old individuals; the niches (light,
//! moisture, temperature of the growing season) are read from the usual ecological
//! indicator values and set by hand, not fitted.

use std::error::Error;
use std::path::Path;

use arbrume_ecosystem::variants::arbrume_species;
use arbrume_ecosystem::{EcosystemData, EcosystemError, PlantData};
use serde_json::{Value, json};

/// One species of the simulation.
#[derive(Debug, Clone, Copy)]
pub struct Plant {
    pub key: &'static str,
    /// Common name.
    pub name: &'static str,
    pub latin: &'static str,
    /// Arbrume preset.
    pub model: &'static str,
    /// Largest height, in meters.
    pub height: f32,
    /// Largest age, in years.
    pub age: f32,
    /// Largest diameter at breast height, in meters.
    pub dbh: f32,
    /// Optimum and range of the light, in hours of sun.
    pub light: [f32; 2],
    /// Optimum and range of the moisture index.
    pub moisture: [f32; 2],
    /// Optimum and range of the temperature of the growing season.
    pub warmth: [f32; 2],
    /// Share of the light its crown lets through.
    pub clear: f32,
    /// Crown radius per meter of height.
    pub crown: f32,
    /// Density of the green wood, in kilograms per cubic meter.
    pub green: f32,
    /// Density of the seasoned wood, in kilograms per cubic meter.
    pub dry: f32,
}

macro_rules! plants {
    ($($key:ident $name:literal $latin:literal $model:literal h $h:literal a $a:literal d $d:literal light $l:tt moist $m:tt warm $t:tt clear $c:literal crown $r:literal wood $green:literal $dry:literal;)*) => {
        &[$(Plant { key: stringify!($key), name: $name, latin: $latin, model: $model, height: $h, age: $a, dbh: $d,
            light: $l, moisture: $m, warmth: $t, clear: $c, crown: $r, green: $green, dry: $dry }),*]
    };
}

/// Every species, north to south.
pub const PLANTS: &[Plant] = plants! {
    downy_birch "Downy birch" "Betula pubescens" "birch_like" h 14.0 a 110.0 d 0.35 light [14.5, 7.0] moist [0.55, 0.45] warm [7.0, 6.5] clear 0.60 crown 0.20 wood 930.0 620.0;
    norway_spruce "Norway spruce" "Picea abies" "spruce_like" h 38.0 a 350.0 d 0.90 light [9.0, 10.0] moist [0.65, 0.38] warm [8.0, 5.2] clear 0.22 crown 0.12 wood 800.0 450.0;
    scots_pine "Scots pine" "Pinus sylvestris" "pine_like" h 28.0 a 350.0 d 0.80 light [14.5, 6.5] moist [0.36, 0.36] warm [10.0, 7.0] clear 0.50 crown 0.16 wood 850.0 520.0;
    larch "European larch" "Larix decidua" "larch_like" h 32.0 a 350.0 d 0.90 light [15.0, 6.0] moist [0.52, 0.40] warm [6.5, 5.5] clear 0.60 crown 0.14 wood 900.0 590.0;
    grey_willow "Grey-leaved willow" "Salix glauca" "thicket_shrub" h 3.6 a 60.0 d 0.08 light [15.0, 6.0] moist [0.60, 0.45] warm [5.0, 5.5] clear 0.50 crown 0.60 wood 850.0 450.0;
    juniper "Common juniper" "Juniperus communis" "upright_shrub" h 5.0 a 200.0 d 0.18 light [15.0, 5.5] moist [0.30, 0.38] warm [9.0, 8.0] clear 0.30 crown 0.25 wood 900.0 560.0;
    beech "European beech" "Fagus sylvatica" "forest_grown_broadleaf" h 38.0 a 300.0 d 1.10 light [8.0, 10.0] moist [0.62, 0.32] warm [13.0, 4.6] clear 0.15 crown 0.19 wood 1000.0 710.0;
    oak "Pedunculate oak" "Quercus robur" "oak_like" h 31.0 a 500.0 d 1.50 light [13.0, 7.5] moist [0.52, 0.42] warm [15.0, 6.0] clear 0.35 crown 0.30 wood 1050.0 700.0;
    sycamore "Sycamore maple" "Acer pseudoplatanus" "maple_like" h 30.0 a 250.0 d 1.00 light [10.0, 9.0] moist [0.70, 0.30] warm [13.0, 5.5] clear 0.22 crown 0.24 wood 920.0 620.0;
    silver_birch "Silver birch" "Betula pendula" "birch_like" h 24.0 a 110.0 d 0.50 light [15.0, 6.0] moist [0.42, 0.45] warm [12.0, 6.5] clear 0.60 crown 0.17 wood 930.0 640.0;
    silver_fir "Silver fir" "Abies alba" "excurrent_conifer" h 42.0 a 400.0 d 1.20 light [8.0, 10.0] moist [0.78, 0.28] warm [11.5, 4.5] clear 0.18 crown 0.13 wood 950.0 450.0;
    hazel "Hazel" "Corylus avellana" "thicket_shrub" h 7.0 a 80.0 d 0.15 light [10.5, 9.0] moist [0.58, 0.36] warm [13.5, 6.0] clear 0.35 crown 0.45 wood 900.0 600.0;
    black_poplar "Black poplar" "Populus nigra" "poplar_like" h 30.0 a 130.0 d 1.10 light [14.5, 6.5] moist [0.92, 0.20] warm [17.0, 6.0] clear 0.45 crown 0.14 wood 850.0 410.0;
    white_willow "White willow" "Salix alba" "willow_like" h 22.0 a 90.0 d 0.90 light [14.5, 6.5] moist [0.96, 0.18] warm [16.0, 6.5] clear 0.45 crown 0.34 wood 850.0 420.0;
    holm_oak "Holm oak" "Quercus ilex" "open_grown_broadleaf" h 18.0 a 400.0 d 0.90 light [12.0, 8.5] moist [0.42, 0.26] warm [20.0, 5.0] clear 0.18 crown 0.34 wood 1150.0 950.0;
    aleppo_pine "Aleppo pine" "Pinus halepensis" "pine_like" h 21.0 a 180.0 d 0.70 light [15.0, 5.5] moist [0.26, 0.24] warm [20.5, 5.0] clear 0.50 crown 0.22 wood 900.0 560.0;
    cypress "Mediterranean cypress" "Cupressus sempervirens" "cypress_like" h 24.0 a 450.0 d 0.70 light [14.0, 7.0] moist [0.34, 0.28] warm [19.5, 5.0] clear 0.20 crown 0.06 wood 850.0 510.0;
    mastic "Mastic shrub" "Pistacia lentiscus" "spreading_shrub" h 4.5 a 90.0 d 0.14 light [14.5, 7.0] moist [0.22, 0.24] warm [21.0, 5.5] clear 0.25 crown 0.60 wood 1100.0 820.0;
    azores_laurel "Azores laurel" "Laurus azorica" "broadleaf" h 17.0 a 200.0 d 0.60 light [9.0, 10.0] moist [0.84, 0.32] warm [19.0, 5.0] clear 0.18 crown 0.24 wood 950.0 630.0;
    chestnut "Sweet chestnut" "Castanea sativa" "open_grown_broadleaf" h 30.0 a 400.0 d 1.50 light [11.0, 8.5] moist [0.68, 0.30] warm [17.0, 4.8] clear 0.22 crown 0.26 wood 1000.0 590.0;
    canary_pine "Canary Island pine" "Pinus canariensis" "pine_like" h 34.0 a 350.0 d 1.00 light [14.5, 6.5] moist [0.42, 0.32] warm [20.0, 5.5] clear 0.45 crown 0.15 wood 900.0 620.0;
    umbrella_acacia "Umbrella thorn" "Vachellia tortilis" "acacia_like" h 13.0 a 180.0 d 0.60 light [15.0, 5.0] moist [0.24, 0.24] warm [26.0, 4.5] clear 0.55 crown 0.50 wood 1150.0 950.0;
    coconut "Coconut palm" "Cocos nucifera" "palm_like" h 21.0 a 90.0 d 0.35 light [15.0, 5.5] moist [0.55, 0.40] warm [27.5, 3.5] clear 0.60 crown 0.20 wood 950.0 600.0;
    gumbo_limbo "Gumbo-limbo" "Bursera simaruba" "open_grown_broadleaf" h 19.0 a 120.0 d 0.70 light [14.0, 7.0] moist [0.48, 0.30] warm [26.0, 4.5] clear 0.40 crown 0.30 wood 800.0 350.0;
    mahogany "Mahogany" "Swietenia mahagoni" "forest_grown_broadleaf" h 27.0 a 300.0 d 1.10 light [11.0, 8.5] moist [0.66, 0.30] warm [25.0, 5.0] clear 0.22 crown 0.25 wood 1000.0 640.0;
    ceiba "Kapok tree" "Ceiba pentandra" "forest_grown_broadleaf" h 44.0 a 250.0 d 1.60 light [9.5, 10.0] moist [0.80, 0.30] warm [26.5, 4.0] clear 0.15 crown 0.22 wood 750.0 320.0;
    cecropia "Trumpet tree" "Cecropia peltata" "broadleaf" h 20.0 a 50.0 d 0.40 light [15.0, 6.0] moist [0.74, 0.30] warm [26.0, 4.0] clear 0.45 crown 0.22 wood 700.0 330.0;
    bamboo "Feathery bamboo" "Bambusa vulgaris" "bamboo_like" h 15.0 a 40.0 d 0.10 light [11.5, 8.0] moist [0.82, 0.28] warm [25.0, 5.0] clear 0.35 crown 0.16 wood 1000.0 650.0;
};

impl Plant {
    fn json(&self) -> Value {
        let slow = self.light[0] < 11.0;
        json!({
            "species": self.key, "name": self.name, "color": "#406040", "model": self.model,
            "hmax": self.height, "q": -4.8, "qVal": 4.8, "a_max": self.age, "pa_max": 0.01,
            "k1": 30, "k2": 220, "k3": 0.2,
            "c_s": self.light[0], "r_s": self.light[1], "c_m": self.moisture[0], "r_m": self.moisture[1],
            "c_t": self.warmth[0], "r_t": self.warmth[1], "c_sl": 0.0, "r_sl": 0.95, "a": 0.2,
            "ct": self.clear, "p_b": if slow { 0.25 } else { 0.12 }, "gr": 0.35,
            "longGrowthSeason": self.warmth[0] > 17.0, "enabled": true,
            "radSlope": self.crown, "radMax": self.crown * self.height,
            "dbhSlope": self.dbh, "dbhMax": self.dbh, "sdi": 450
        })
    }

    /// The parameters of the simulation.
    fn data(&self) -> Result<PlantData, EcosystemError> {
        let list = json!({ "ObjectsCollection": [self.json()] }).to_string();
        Ok(EcosystemData::from_json(&list)?.plants.remove(0))
    }

    /// Diameter at breast height of a tree of `height` meters: close to proportional, as
    /// stands of one species grow, with stouter old trees.
    #[must_use]
    pub fn diameter(&self, height: f32) -> f32 {
        let t = (height / self.height).clamp(0.0, 1.0);
        self.dbh * (0.55 * t + 0.45 * t.powi(4))
    }
}

/// Roots that come out of the ground around the trunk, and the foot of the trunk that spreads
/// into them (`flare` and lobes of its `[geometry]`). Those of a real tree run just under the
/// ground; only what shows is meshed. Every number is chosen by eye.
fn roots(key: &str) -> Option<[toml::Table; 2]> {
    // Reach of the long roots, their number, length over which they show, how much, then the
    // widening of the trunk at the ground and how deep it is cut between the roots.
    let [reach, count, shown, rise, foot, cut] = match key {
        "ceiba" => [8.0, 7.0, 4.0, 0.9, 2.2, 0.85],
        "beech" | "mahogany" => [7.0, 7.0, 3.0, 0.66, 1.1, 0.7],
        "norway_spruce" | "silver_fir" | "sycamore" => [6.5, 7.0, 2.6, 0.62, 0.9, 0.65],
        "oak" | "chestnut" | "holm_oak" | "gumbo_limbo" | "azores_laurel" => [6.0, 7.0, 2.2, 0.6, 1.1, 0.65],
        "scots_pine" | "canary_pine" | "aleppo_pine" | "larch" | "black_poplar" | "white_willow" => [5.5, 6.0, 1.9, 0.55, 0.8, 0.55],
        "downy_birch" | "silver_birch" | "cypress" | "umbrella_acacia" | "cecropia" => [4.0, 6.0, 1.4, 0.5, 0.7, 0.5],
        _ => return None,
    };
    let text = format!(
        "habit = \"plate\"\nprimaries = {count:.0}\naxis_length = {{ by_order = [{reach:?}, {:?}, 0.4] }}\nexposed = {rise:?}\n\
         exposed_length = {shown:?}\nexposed_wave = 0.5\nshown_depth = 0.06\nflare = 0.6\nflare_length = {:?}\ngnarl = 30.0",
        0.25 * reach,
        0.6 * shown,
    );
    let trunk = format!("flare = {foot:?}\nbuttress_lobes = {count:.0}\nbuttress_depth = {cut:?}");
    Some([text.parse().ok()?, trunk.parse().ok()?])
}

/// Radius of the trunk without its roots, from that of its foot, which carries the pipes of
/// both: as many of each, added by area.
#[must_use]
pub fn trunk(key: &str, foot: f32) -> f32 {
    if roots(key).is_some() { foot * std::f32::consts::FRAC_1_SQRT_2 } else { foot }
}

/// What sets a species apart from the preset it is grown from, laid over its file. Hazel is a
/// stool of many straight stems with broad toothed leaves, that keeps its shaded branches: the
/// preset sheds them all with age. Every number is chosen by eye.
fn own(key: &str) -> &'static str {
    match key {
        "hazel" => {
            r#"
            [bark]
            color = [0.2, 0.15, 0.105]
            young_color = [0.19, 0.15, 0.085]
            [foliage]
            color = [0.115, 0.225, 0.05]
            density = 1.0
            inclination_deg = 65.0
            length = 0.06
            per_node = 1
            width_ratio = 0.8
            [foliage.margin]
            depth = 0.09
            kind = "serrate"
            teeth = 22
            [foliage.twig]
            divergence_deg = 180.0
            leaves = 7
            length = 0.18
            [geometry]
            tip_radius = 0.0025
            [growth]
            stem_angle = 17.0
            stem_spread = 0.4
            stems = 15
            [growth.gravitropic_setpoint]
            by_order = [12.0, 50.0, 70.0]
            [growth.internode_length]
            by_order = [0.13, 0.085, 0.07, 0.06]
            [growth.self_organization]
            shedding_threshold = 0.002
            [growth.shoot_length]
            by_order = [0.62, 0.36, 0.26, 0.2]
            [variation]
            scale = [1.2, 1.6]
            [variation.jitter]
            "growth.stems" = 0.2
            "#
        }
        _ => "",
    }
}

/// Lays the values of `over` on those of `file`, table by table.
fn lay(file: &mut toml::Table, over: toml::Table) {
    for (key, value) in over {
        match (file.get_mut(&key), value) {
            (Some(toml::Value::Table(below)), toml::Value::Table(above)) => lay(below, above),
            (_, value) => {
                file.insert(key, value);
            }
        }
    }
}

/// What lives on the branches of a species: the witches' brooms that the rust
/// *Melampsorella caryophyllacearum* makes silver fir grow, and mistletoe.
fn guests(key: &str) -> &'static str {
    match key {
        "silver_fir" => {
            "[[guests]]\nspecies = \"fir_broom\"\nprobability = 0.35\ncount = [1, 2]\nheight = [0.2, 0.75]\nalong = [0.25, 0.75]\n\
             branch_radius = 0.012\nage = [6, 10]\nscale = [0.8, 1.7]\nupright = 0.9\nswelling = 0.9"
        }
        "black_poplar" => {
            "[[guests]]\nspecies = \"mistletoe_like\"\nprobability = 0.5\ncount = [3, 7]\nheight = [0.35, 0.95]\nalong = [0.3, 0.8]\n\
             branch_radius = 0.01\nage = [5, 9]\nscale = [0.6, 1.3]"
        }
        _ => "",
    }
}

/// Writes the species file each tree is grown from in `folder`, and returns its name there.
pub fn write_species(plant: &Plant, folder: &Path) -> Result<String, Box<dyn Error>> {
    let mut file: toml::Table = arbrume_species(plant.model, Path::new("."))?.to_toml_string()?.parse()?;
    lay(&mut file, own(plant.key).parse()?);
    file.extend(guests(plant.key).parse::<toml::Table>()?);
    if let Some([roots, trunk]) = roots(plant.key) {
        file.insert("roots".to_owned(), roots.into());
        let geometry = file.entry("geometry").or_insert_with(|| toml::Table::new().into());
        geometry.as_table_mut().ok_or("a species without geometry")?.extend(trunk);
    }
    let name = format!("{}.toml", plant.key);
    std::fs::write(folder.join(&name), toml::to_string(&file)?)?;
    Ok(name)
}

/// The species `which` as a preset of the simulation, with their light patterns.
pub fn ecosystem(which: &[usize]) -> Result<EcosystemData, EcosystemError> {
    let mut data = EcosystemData {
        plants: which.iter().map(|s| PLANTS[*s].data()).collect::<Result<_, _>>()?,
    };
    data.generate_lips();
    Ok(data)
}

/// A small plant of the ground or of the sea floor, drawn but not simulated.
#[derive(Debug, Clone, Copy)]
pub struct Small {
    pub key: &'static str,
    /// Arbrume preset.
    pub model: &'static str,
    /// Age it is grown to, in growth cycles.
    pub age: u16,
    /// Quality of its finest mesh: flowers and heads of grass are lost below 1.
    pub quality: f32,
}

/// Every small plant.
pub const UNDERGROWTH: &[Small] = &[
    Small { key: "fern", model: "fern_like", age: 2, quality: 0.35 },
    Small { key: "clump_grass", model: "clump_grass_like", age: 2, quality: 0.35 },
    Small { key: "herb", model: "rosette_herb", age: 1, quality: 0.35 },
    Small { key: "perennial", model: "bed_perennial_like", age: 3, quality: 0.35 },
    Small { key: "heath", model: "spreading_shrub", age: 3, quality: 0.35 },
    Small { key: "seagrass", model: "seagrass_like", age: 3, quality: 0.35 },
    Small { key: "kelp", model: "kelp_like", age: 4, quality: 0.35 },
    Small { key: "sargassum", model: "sargassum_like", age: 4, quality: 0.35 },
    Small { key: "staghorn_coral", model: "staghorn_coral_like", age: 6, quality: 0.35 },
    Small { key: "table_coral", model: "table_coral_like", age: 6, quality: 0.35 },
    Small { key: "sea_fan", model: "sea_fan_like", age: 5, quality: 0.35 },
    Small { key: "tube_sponge", model: "tube_sponge_like", age: 3, quality: 0.35 },
    Small { key: "meadow_grass", model: "meadow_grass_like", age: 2, quality: 1.0 },
    Small { key: "fescue", model: "fescue_like", age: 2, quality: 1.0 },
    Small { key: "hair_grass", model: "hair_grass_like", age: 2, quality: 1.0 },
    Small { key: "wild_barley", model: "wild_barley_like", age: 2, quality: 1.0 },
    Small { key: "feather_grass", model: "feather_grass_like", age: 2, quality: 1.0 },
    Small { key: "savanna_grass", model: "savanna_grass_like", age: 2, quality: 1.0 },
    Small { key: "beach_grass", model: "beach_grass_like", age: 2, quality: 1.0 },
    Small { key: "wood_sedge", model: "wood_sedge_like", age: 2, quality: 1.0 },
    Small { key: "reed", model: "reed_like", age: 2, quality: 1.0 },
    Small { key: "cotton_grass", model: "cotton_grass_like", age: 2, quality: 1.0 },
    Small { key: "oxeye_daisy", model: "oxeye_daisy_like", age: 2, quality: 1.0 },
    Small { key: "buttercup", model: "buttercup_like", age: 2, quality: 1.0 },
    Small { key: "dandelion", model: "dandelion_like", age: 2, quality: 1.0 },
    Small { key: "poppy", model: "poppy_like", age: 2, quality: 1.0 },
    Small { key: "cow_parsley", model: "cow_parsley_like", age: 2, quality: 1.0 },
    Small { key: "fireweed", model: "fireweed_like", age: 2, quality: 1.0 },
    Small { key: "foxglove", model: "foxglove_like", age: 2, quality: 1.0 },
    Small { key: "bluebell", model: "bluebell_like", age: 2, quality: 1.0 },
    Small { key: "wood_anemone", model: "wood_anemone_like", age: 2, quality: 1.0 },
    Small { key: "lily_of_the_valley", model: "lily_of_the_valley_like", age: 2, quality: 1.0 },
    Small { key: "stitchwort", model: "stitchwort_like", age: 2, quality: 1.0 },
    Small { key: "heather", model: "heather_like", age: 2, quality: 1.0 },
    Small { key: "lavender", model: "lavender_like", age: 2, quality: 1.0 },
    Small { key: "lantana", model: "lantana_like", age: 3, quality: 1.0 },
    Small { key: "heliconia", model: "heliconia_like", age: 2, quality: 1.0 },
];
