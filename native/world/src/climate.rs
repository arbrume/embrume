//! Climate and biomes.
//!
//! The map stands for a whole planet: from its north to its south edge it goes from one polar
//! ice to the other, so that one voyage meets the biomes of an ocean margin in their real
//! order, twice. The south mirrors the north. Everything else follows from usual relations: sea-level
//! temperature by latitude, a lapse rate, the wind belts, rain forced by relief, and
//! Holdridge's evapotranspiration.

use rayon::prelude::*;
use serde::Serialize;

use crate::grid::{Grid, fbm, smoothstep, to_z};

/// Degrees of latitude at meters from the equator. The slow parts give each belt of climate
/// room for islands of its own; the fast ones lie in the straits between them.
const LATITUDES: [(f32, f32); 10] = [
    (0.0, 0.0),
    (1600.0, 14.0),
    (1950.0, 23.0),
    (2700.0, 32.0),
    (3050.0, 44.0),
    (4800.0, 54.0),
    (5200.0, 58.0),
    (6400.0, 63.0),
    (7000.0, 70.0),
    (8192.0, 78.0),
];
/// Fall of temperature with altitude, in degrees Celsius per meter: 6.5 per kilometer in
/// nature. Here 900 m stand for 2 000, or no summit would reach the tree line.
pub const LAPSE: f32 = 0.0145;
/// Columns of the climate maps.
pub const SAMPLES: usize = 1024;

/// Climate of the sea shore by latitude: mean annual temperature in degrees Celsius and
/// annual rain in millimeters. Close to the Atlantic coasts, with the desert belt as narrow
/// and as wet as its islands (Canaries, Cape Verde).
const SHORE: [(f32, f32, f32); 13] = [
    (0.0, 27.5, 2500.0),
    (10.0, 27.5, 2300.0),
    (14.0, 27.0, 1900.0),
    (20.0, 25.5, 1350.0),
    (25.0, 23.5, 800.0),
    (30.0, 21.0, 430.0),
    (35.0, 18.5, 470.0),
    (42.0, 15.0, 720.0),
    (49.0, 11.3, 950.0),
    (57.0, 7.5, 1050.0),
    (70.0, 1.0, 750.0),
    (74.0, -3.0, 500.0),
    (78.0, -8.0, 300.0),
];

/// Temperature and rain of [`SHORE`] at a latitude, north or south.
fn shore(latitude: f32) -> (f32, f32) {
    let latitude = latitude.abs();
    let last = SHORE.len() - 1;
    let k = SHORE.iter().rposition(|r| r.0 <= latitude).unwrap_or(0).min(last - 1);
    let (a, b) = (SHORE[k], SHORE[k + 1]);
    let t = ((latitude - a.0) / (b.0 - a.0)).clamp(0.0, 1.0);
    (a.1 + (b.1 - a.1) * t, a.2 + (b.2 - a.2) * t)
}

/// Latitude of a place, in degrees, positive in the north.
pub fn latitude(z: f32) -> f32 {
    let far = z.abs().min(LATITUDES[LATITUDES.len() - 1].0);
    let k = LATITUDES.iter().rposition(|l| l.0 <= far).unwrap_or(0).min(LATITUDES.len() - 2);
    let (a, b) = (LATITUDES[k], LATITUDES[k + 1]);
    -z.signum() * (a.1 + (b.1 - a.1) * (far - a.0) / (b.0 - a.0))
}

/// Mean annual temperature at sea level.
pub fn sea_temperature(latitude: f32) -> f32 {
    shore(latitude).0
}

/// Half the difference between the warmest and the coldest month.
pub fn seasonality(latitude: f32) -> f32 {
    1.2 + 5.8 * smoothstep(14.0, 44.0, latitude.abs())
}

fn base_rain(latitude: f32) -> f32 {
    shore(latitude).1
}

/// Maps of the climate, of `SAMPLES` columns.
#[derive(Debug, Clone)]
pub struct Climate {
    /// Mean annual temperature, in degrees Celsius.
    pub temperature: Grid,
    /// Annual rain, in millimeters.
    pub rain: Grid,
}

/// The prevailing wind blows from the west beyond the horse latitudes and from the east in
/// the trades.
fn westerly(latitude: f32) -> bool {
    latitude.abs() > 30.0
}

/// Rain factor of one row: moist air drops water where the ground lifts it and dries the
/// lee, then takes up water again over the sea. The wind goes around the world: the first
/// round only finds how much water the air carries where the second one starts.
fn orographic(row: &[f32], cell: f32, west: bool) -> Vec<f32> {
    let n = row.len();
    let at = |k: usize| if west { k } else { n - 1 - k };
    let mut out = vec![1.0; n];
    let (mut water, mut before) = (1.0_f32, 0.0_f32);
    for k in 0..2 * n {
        let h = row[at(k % n)].max(0.0);
        let lift = (h - before) / cell;
        before = h;
        let forced = (lift * 6.0).max(-0.55);
        let rate = water * (0.85 + forced).max(0.12);
        out[at(k % n)] = rate * (1.0 + h / 1400.0);
        water -= rate * cell / 14_000.0;
        let gain = if h <= 0.0 { cell / 1800.0 } else { cell / 9000.0 };
        water += (1.0 - water) * gain;
    }
    out
}

impl Climate {
    pub fn new(h: &Grid, seed: u32) -> Self {
        let h = h.reduced(h.n / SAMPLES);
        let broad = h.map(|v| v.max(0.0)).blurred(6);
        let (n, cell) = (h.n, h.cell());
        let factor: Vec<f32> = broad
            .v
            .par_chunks(n)
            .enumerate()
            .flat_map_iter(|(j, row)| orographic(row, cell, westerly(latitude(to_z(j, cell)))))
            .collect();
        // Real gauges a few kilometers apart differ by less than the bare model.
        let factor = Grid { n, v: factor }.blurred(8).map(|f| f.max(0.0).powf(0.62));
        let rain = Grid::from_fn(n, |x, z| {
            let drift = 2.5 * fbm(x, z, 5000.0, 2, seed ^ 41);
            base_rain(latitude(z).abs() + drift) * factor.sample(x, z)
        });
        let temperature = Grid::from_fn(n, |x, z| sea_temperature(latitude(z)) - LAPSE * h.sample(x, z).max(0.0));
        Self { temperature, rain }
    }

    /// Mean annual temperature at a point of altitude `y`.
    pub fn temperature_at(&self, z: f32, y: f32) -> f32 {
        sea_temperature(latitude(z)) - LAPSE * y.max(0.0)
    }
}

/// Rain over potential evapotranspiration (Holdridge 1967): under 1 the land is dry.
pub fn humidity(temperature: f32, rain: f32) -> f32 {
    rain / (58.93 * temperature.clamp(1.0, 30.0))
}

/// The biomes, in the order of their codes in the maps.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize)]
#[repr(u8)]
pub enum Biome {
    Sea,
    Beach,
    Tundra,
    Boreal,
    TemperateRainforest,
    TemperateForest,
    Mediterranean,
    Steppe,
    Savanna,
    TropicalDryForest,
    TropicalRainforest,
    Wetland,
    Rock,
    Snow,
    /// The shelves at both ends of the world.
    Ice,
}

impl Biome {
    pub const ALL: [Self; 15] = [
        Self::Sea,
        Self::Beach,
        Self::Tundra,
        Self::Boreal,
        Self::TemperateRainforest,
        Self::TemperateForest,
        Self::Mediterranean,
        Self::Steppe,
        Self::Savanna,
        Self::TropicalDryForest,
        Self::TropicalRainforest,
        Self::Wetland,
        Self::Rock,
        Self::Snow,
        Self::Ice,
    ];

    /// The zonal biome of a climate: trees stop where the warmest month is under 10
    /// degrees (Köppen), the rest follows Whittaker's diagram.
    pub fn of_climate(temperature: f32, warmest: f32, rain: f32) -> Self {
        let wet = humidity(temperature, rain);
        if warmest < 3.0 {
            Self::Snow
        } else if warmest < 10.0 {
            Self::Tundra
        } else if temperature < 6.0 {
            Self::Boreal
        } else if temperature < 13.0 {
            if wet < 0.45 {
                Self::Steppe
            } else if rain > 1700.0 {
                Self::TemperateRainforest
            } else {
                Self::TemperateForest
            }
        } else if temperature < 20.0 {
            match wet {
                w if w < 0.36 => Self::Steppe,
                w if w < 1.15 => Self::Mediterranean,
                _ => Self::TemperateRainforest,
            }
        } else {
            match wet {
                w if w < 0.3 => Self::Steppe,
                w if w < 0.62 => Self::Savanna,
                w if w < 1.05 => Self::TropicalDryForest,
                _ => Self::TropicalRainforest,
            }
        }
    }

    /// Colour on the map.
    pub fn color(self) -> [f32; 3] {
        match self {
            Self::Sea => [0.1, 0.3, 0.45],
            Self::Beach => [0.93, 0.87, 0.68],
            Self::Tundra => [0.68, 0.70, 0.52],
            Self::Boreal => [0.24, 0.42, 0.34],
            Self::TemperateRainforest => [0.16, 0.46, 0.30],
            Self::TemperateForest => [0.36, 0.60, 0.28],
            Self::Mediterranean => [0.60, 0.62, 0.32],
            Self::Steppe => [0.84, 0.75, 0.50],
            Self::Savanna => [0.80, 0.70, 0.32],
            Self::TropicalDryForest => [0.55, 0.62, 0.22],
            Self::TropicalRainforest => [0.10, 0.45, 0.16],
            Self::Wetland => [0.35, 0.55, 0.50],
            Self::Rock => [0.55, 0.53, 0.50],
            Self::Snow => [0.96, 0.97, 1.0],
            Self::Ice => [0.80, 0.90, 0.97],
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn zone(latitude: f32, height: f32) -> Biome {
        let t = sea_temperature(latitude) - LAPSE * height;
        Biome::of_climate(t, t + seasonality(latitude), base_rain(latitude))
    }

    #[test]
    fn the_south_mirrors_the_north() {
        assert_eq!([latitude(-9000.0), latitude(0.0).abs(), latitude(9000.0)], [78.0, 0.0, -78.0]);
        for k in 0..800 {
            let z = k as f32 * 10.0;
            assert_eq!(latitude(-z), -latitude(z));
            assert!(latitude(z + 10.0) < latitude(z));
            let l = latitude(z);
            assert_eq!((sea_temperature(l), seasonality(l), base_rain(l)), (sea_temperature(-l), seasonality(-l), base_rain(-l)));
        }
    }

    #[test]
    fn the_rain_of_a_mountain_does_not_know_the_seam() {
        let hill = |at: usize| (0..64).map(|k: usize| if (k + 64 - at) % 64 < 5 { 600.0 } else { -20.0 }).collect::<Vec<f32>>();
        for west in [true, false] {
            let (middle, seam) = (orographic(&hill(20), 512.0, west), orographic(&hill(62), 512.0, west));
            assert!((0..64).all(|k| (middle[k] - seam[(k + 42) % 64]).abs() < 0.02));
        }
    }

    #[test]
    fn zones_follow_latitude_and_height() {
        assert_eq!(zone(72.0, 10.0), Biome::Tundra);
        assert_eq!(zone(62.0, 10.0), Biome::Boreal);
        assert_eq!(zone(50.0, 10.0), Biome::TemperateForest);
        assert_eq!(zone(40.0, 10.0), Biome::Mediterranean);
        assert_eq!(zone(12.0, 10.0), Biome::TropicalRainforest);
        // Up a mountain of the temperate zone: conifers, meadows, snow.
        assert_eq!(zone(50.0, 450.0), Biome::Boreal);
        assert_eq!(zone(50.0, 700.0), Biome::Tundra);
        assert_eq!(zone(66.0, 700.0), Biome::Snow);
    }
}
