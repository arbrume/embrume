//! The native part of Embrume: the world, its plants, the sea and the weather.
use godot::prelude::*;

mod air;
mod cave;
mod crag;
mod edges;
mod forest;
mod ice;
mod landmark;
mod models;
mod people;
mod placing;
mod scenery;
mod world;

struct Embrume;

#[gdextension]
unsafe impl ExtensionLibrary for Embrume {}
