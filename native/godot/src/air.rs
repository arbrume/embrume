//! The sea and the weather, for the scripts.
use godot::classes::{Image, image};
use godot::prelude::*;
use embrume_world::noises;
use embrume_world::sea::{Sea, bearing};
use embrume_world::weather::{SAMPLES, SPAN, Weather};

#[derive(GodotClass)]
#[class(init, base = RefCounted)]
pub struct EmbrumeSea {
    sea: Sea,
}

#[godot_api]
impl EmbrumeSea {
    #[func]
    fn blow(&mut self, wind: Vector2, seconds: f32) {
        self.sea.blow([wind.x, wind.y], seconds);
    }

    /// Height of the surface at a place of the given depth.
    #[func]
    fn height(&self, x: f32, z: f32, depth: f32, time: f32) -> f32 {
        self.sea.height(x, z, depth, time)
    }

    /// How high the waves lift a plate of ice of `radius` meters.
    #[func]
    fn heave(&self, x: f32, z: f32, depth: f32, radius: f32, time: f32) -> f32 {
        self.sea.heave(x, z, depth, radius, time)
    }

    /// Wave vector, amplitude and phase at `time` of every wave, for the shader.
    #[func]
    fn waves(&self, time: f32) -> PackedVector4Array {
        let phase = |w: &embrume_world::sea::Wave| (w.phase - w.omega * time).rem_euclid(std::f32::consts::TAU);
        self.sea.waves.iter().map(|w| Vector4::new(w.k[0], w.k[1], w.amplitude, phase(w))).collect()
    }

    #[func]
    fn significant_height(&self) -> f32 {
        self.sea.significant_height()
    }
}

#[derive(GodotClass)]
#[class(init, base = RefCounted)]
pub struct EmbrumeWeather {
    #[init(val = Weather { seed: 7 })]
    weather: Weather,
}

#[godot_api]
impl EmbrumeWeather {
    #[func]
    fn set_seed(&mut self, seed: i64) {
        self.weather.seed = seed as u32;
    }

    /// The weather at a place, `hours` after the start of the game.
    #[func]
    fn at(&self, x: f32, z: f32, hours: f32) -> VarDictionary {
        let l = self.weather.at(x, z, hours);
        let mut out = VarDictionary::new();
        out.set("wind", Vector2::new(l.wind[0], l.wind[1]));
        out.set("bearing", bearing(l.wind));
        out.set("pressure", 1013.0 + l.pressure);
        out.set("cover", l.cover);
        out.set("layer", l.layer);
        out.set("rain", l.rain);
        out.set("fog", l.fog);
        out.set("temperature", l.temperature);
        out
    }

    /// Cover, layer, rain and fog as an RGBA image, [`Self::span`] meters from north to south.
    #[func]
    fn map(&self, hours: f32) -> Option<Gd<Image>> {
        let texels = self.weather.map(hours);
        let bytes: PackedByteArray = texels.iter().flatten().copied().collect();
        let n = SAMPLES as i32;
        Image::create_from_data(n, n, false, image::Format::RGBA8, &bytes)
    }

    /// The steady part of the wind at a place, without the lows and highs, towards the east.
    #[func]
    fn belt(z: f32) -> f32 {
        embrume_world::weather::belt(embrume_world::climate::latitude(z))
    }

    #[func]
    fn span(&self) -> f32 {
        SPAN
    }
}

/// Noises made once at the start.
#[derive(GodotClass)]
#[class(no_init, base = RefCounted)]
pub struct EmbrumeNoise {}

#[godot_api]
impl EmbrumeNoise {
    /// Slices of the three-dimensional noise of the clouds.
    #[func]
    fn clouds() -> Array<Gd<Image>> {
        let n = noises::CLOUD;
        let texels = noises::clouds();
        let slice = |s: &[[u8; 2]]| {
            let bytes: PackedByteArray = s.iter().flatten().copied().collect();
            Image::create_from_data(n as i32, n as i32, false, image::Format::RG8, &bytes)
        };
        texels.chunks(n * n).filter_map(slice).collect()
    }

    /// Normals of the ripples of the sea.
    #[func]
    fn ripples() -> Option<Gd<Image>> {
        let n = noises::RIPPLES as i32;
        let bytes: PackedByteArray = noises::ripples().iter().flatten().copied().collect();
        let mut image = Image::create_from_data(n, n, false, image::Format::RGB8, &bytes)?;
        image.generate_mipmaps();
        Some(image)
    }
}
