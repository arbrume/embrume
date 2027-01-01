//! The land of a world, step by step: relief, cliffs, rivers, ice and special places.
use std::time::Instant;

use arbrume_geology::RegionError;

use crate::cliffs::{Cliffs, Shore};
use crate::climate::Climate;
use crate::grid::Grid;
use crate::sites::{self, Site};
use crate::terrain::{TerrainOptions, terrain};
use crate::water::{self, Water};
use crate::ice;

pub struct Land {
    pub heights: Grid,
    pub climate: Climate,
    pub water: Water,
    /// The limestone coast of the first island, if it has a shore for one.
    pub cliffs: Option<Cliffs>,
    pub sites: Vec<Site>,
}

impl Land {
    /// Makes the land of a world.
    ///
    /// # Errors
    /// When the rock of the cliffs cannot be read, or the sea cannot cut it.
    pub fn new(seed: u32) -> Result<Self, RegionError> {
        let start = Instant::now();
        let mut heights = terrain(&TerrainOptions { seed, ..Default::default() });
        eprintln!("relief {:.1?}", start.elapsed());
        let shore = Shore::choose(&heights, seed)?;
        if let Some(s) = &shore {
            s.raise(&mut heights);
        }
        let climate = Climate::new(&heights, seed);
        let mut water = water::shape(&mut heights, &climate, seed);
        eprintln!("water {:.1?}: {} reaches", start.elapsed(), water.streams.len());
        let cliffs = shore.map(|s| s.cut(&mut heights, &mut water)).transpose()?;
        if let Some(c) = &cliffs {
            eprintln!("cliffs {:.1?}: about {:.0?}, first beach {:.1?}", start.elapsed(), c.middle, c.start);
        }
        ice::lay(&mut heights);
        let sites = sites::choose(&mut heights, &water, seed);
        Ok(Self { heights, climate, water, cliffs, sites })
    }
}
