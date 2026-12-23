//! The native part of Rivebrume: the world, its plants, the sea and the weather.
use godot::prelude::*;

mod air;
mod forest;
mod models;
mod placing;
mod world;

struct Rivebrume;

#[gdextension]
unsafe impl ExtensionLibrary for Rivebrume {}
