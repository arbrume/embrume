//! The weather: pressure systems that drift with the wind belts, and the wind, clouds and
//! rain that follow from them.
//!
//! Everything is a function of the time and the seed, so a saved game needs only its clock.
//! The systems are scaled down with the map: a depression is some kilometers wide and
//! crosses it in about a day.
use crate::climate::{latitude, seasonality};
use crate::grid::{DEPTH, WIDTH, draw, fbm, gap, smoothstep, wrap};

/// Samples per side of the weather map.
pub const SAMPLES: usize = 96;
/// The weather map reaches this far from north to south, in meters, beyond the poles; it is as
/// wide as the world and repeats.
pub const SPAN: f32 = 40_960.0;
/// Lows and highs around the world at one time.
const SYSTEMS: i32 = 9;
/// Way of a system from its birth to its death, in meters: once around the world.
const TRACK: f32 = WIDTH;

/// The weather at one place.
#[derive(Debug, Clone, Copy, Default)]
pub struct Local {
    /// Wind at 10 m, in meters per second, towards east and south.
    pub wind: [f32; 2],
    /// Pressure less its mean, in hectopascals.
    pub pressure: f32,
    /// Share of the sky under clouds.
    pub cover: f32,
    /// 0 for fair-weather heaps, 1 for a rain-bearing layer.
    pub layer: f32,
    /// Rain, in millimeters per hour.
    pub rain: f32,
    /// Fog at the sea level, in `[0, 1]`.
    pub fog: f32,
    /// Air temperature, in degrees Celsius.
    pub temperature: f32,
}

/// One low or high at a moment.
struct System {
    at: [f32; 2],
    /// Pressure at its center: negative for a low.
    depth: f32,
    /// 1 in the north, -1 in the south, where everything turns the other way.
    side: f32,
    radius: f32,
}

#[derive(Debug, Clone, Copy)]
pub struct Weather {
    pub seed: u32,
}

/// Speed of the systems towards the east, in meters per hour of the game.
fn drift(lat: f32) -> f32 {
    if lat.abs() > 30.0 { 1300.0 } else { -900.0 }
}

/// 1 in the north, -1 in the south, and in between about the equator.
fn side(lat: f32) -> f32 {
    2.0 * smoothstep(-8.0, 8.0, lat) - 1.0
}

/// The steady part of the wind at a latitude, in meters per second towards the east: trades, calm
/// horse latitudes at 30 degrees, then west winds that grow towards the ice. The south mirrors the north.
#[must_use]
pub fn belt(lat: f32) -> f32 {
    let lat = lat.abs();
    if lat > 30.0 {
        6.3 * smoothstep(30.0, 44.0, lat) + 3.7 * smoothstep(50.0, 66.0, lat)
    } else {
        -6.0 * smoothstep(30.0, 22.0, lat)
    }
}

impl Weather {
    /// The systems at `hours` since the start of the game.
    fn systems(&self, hours: f32) -> Vec<System> {
        (0..SYSTEMS)
            .map(|k| {
                let lane = |c: u32| draw(k, 7, self.seed ^ (300 + c));
                let home = (k as f32 + 0.5) / SYSTEMS as f32 * 1.15 * DEPTH - 0.575 * DEPTH;
                let speed = drift(latitude(home)) * (0.75 + 0.5 * lane(0));
                let way = lane(1) * TRACK + speed * hours;
                let turn = (way / TRACK).floor();
                let d = |c: u32| draw(k, turn as i32, self.seed ^ (320 + c));
                let along = way - turn * TRACK;
                // It comes and goes slowly, each time at another place around the world.
                let life = smoothstep(0.0, 6000.0, along) * (1.0 - smoothstep(TRACK - 6000.0, TRACK, along));
                let lat = latitude(home);
                let east = way + WIDTH * draw(k, turn as i32, self.seed ^ 326);
                let depth = if d(0) < 0.62 { -(6.0 + 26.0 * d(1) * d(1)) } else { 5.0 + 9.0 * d(1) };
                System {
                    at: [wrap(east), home + 2200.0 * (d(2) - 0.5) + 900.0 * (along / 5000.0 + 6.0 * d(3)).sin()],
                    depth: depth * life * if lat.abs() > 30.0 { 1.0 } else { 0.55 },
                    side: side(lat),
                    radius: 2600.0 + 2400.0 * d(4),
                }
            })
            .collect()
    }

    /// The weather at a place, `hours` after the start of the game.
    #[must_use]
    pub fn at(&self, x: f32, z: f32, hours: f32) -> Local {
        self.local(&self.systems(hours), x, z, hours)
    }

    fn local(&self, systems: &[System], x: f32, z: f32, hours: f32) -> Local {
        let (lat, half) = (latitude(z).abs(), side(latitude(z)));
        let belt = belt(lat);
        let mut wind = [belt, half * if lat > 30.0 { -0.8 } else { 1.8 } * (belt / 6.0).abs()];
        let (mut pressure, mut front) = (0.0_f32, 0.0_f32);
        for s in systems {
            let (dx, dz) = (gap(s.at[0], x), z - s.at[1]);
            let r = dx.hypot(dz).max(1.0);
            let u = r / s.radius;
            let bell = (-u * u).exp();
            pressure += s.depth * bell;
            // Around a low the air turns counter-clockwise in the north, clockwise in the
            // south, and a little inwards; the speed follows the pressure gradient.
            let speed = -s.depth * 0.95 * u * bell;
            let (ex, ez) = (dx / r, dz / r);
            let inward = 0.35 * speed;
            wind[0] += s.side * speed * ez - inward * ex;
            wind[1] += -s.side * speed * ex - inward * ez;
            if s.depth < 0.0 {
                front = front.max(self.front(s, dx, dz * s.side, u) * smoothstep(3.0, 14.0, -s.depth));
            }
        }
        self.sky(x, z, hours, (wind, pressure, front))
    }

    /// The cold front of a low: a band that trails from its center to the equator, `dz` meters
    /// that way.
    fn front(&self, s: &System, dx: f32, dz: f32, u: f32) -> f32 {
        let bend = -0.5 * dz - dz * dz.abs() / (6.0 * s.radius);
        let band = ((dx - bend) / 900.0).powi(2);
        if dz < 0.0 { 0.0 } else { (-band).exp() * (1.0 - smoothstep(1.4, 2.4, u)) * smoothstep(0.0, 0.4 * s.radius, dz) }
    }

    fn sky(&self, x: f32, z: f32, hours: f32, (mut wind, pressure, front): ([f32; 2], f32, f32)) -> Local {
        let lat = latitude(z).abs();
        let t = hours * 840.0;
        let patchy = fbm(x - t, z + 0.3 * t, 7000.0, 4, self.seed ^ 351);
        // Dry belt about 25 degrees, wet tropics and mid-latitudes.
        let moist = 0.42 - 0.24 * (-((lat - 28.0) / 7.0).powi(2)).exp();
        let lift = (-pressure / 14.0).clamp(-0.8, 1.0);
        let day = (hours / 24.0).fract();
        let heat = (-((day - 0.62) / 0.12).powi(2)).exp();
        // Showers of the hot afternoons.
        let storm = smoothstep(26.0, 16.0, lat) * heat * smoothstep(0.05, 0.35, patchy);
        let gust = 1.0 + 0.5 * storm + 0.35 * front;
        wind = wind.map(|w| w * gust);
        let speed = wind[0].hypot(wind[1]);
        // A gale brings its clouds and its rain.
        let blow = smoothstep(12.0, 20.0, speed);
        let cover = (moist + 0.55 * lift + 0.45 * front + 0.75 * patchy + 0.35 * storm + 0.55 * blow).clamp(0.0, 1.0);
        let layer = (0.75 * lift + front + 0.5 * storm).clamp(0.85 * blow, 1.0);
        let wet = smoothstep(0.62, 0.95, cover) * smoothstep(0.3, 0.8, layer);
        let rain = 9.0 * wet * (0.35 + front + 1.8 * storm);
        let night = 0.5 + 0.5 * ((day - 0.2) * std::f32::consts::TAU).cos();
        let calm = 1.0 - smoothstep(2.5, 6.5, speed);
        let fog = calm * smoothstep(0.45, 0.95, night) * smoothstep(0.0, 0.3, patchy + 0.12) * smoothstep(24.0, 38.0, lat);
        let swing = 3.2 * (1.0 - 0.6 * cover) * ((day - 0.625) * std::f32::consts::TAU).cos();
        // The game plays in the growing season.
        let temperature = crate::climate::sea_temperature(lat) + 0.7 * seasonality(lat) + swing - 2.5 * layer;
        Local { wind, pressure, cover, layer, rain, fog, temperature }
    }

    /// Cover, layer, rain (30 mm/h at 1) and fog over the world, one byte each.
    #[must_use]
    pub fn map(&self, hours: f32) -> Vec<[u8; 4]> {
        let systems = self.systems(hours);
        let byte = |v: f32| (v.clamp(0.0, 1.0) * 255.0 + 0.5) as u8;
        (0..SAMPLES * SAMPLES)
            .map(|k| {
                let at = |i: usize, side: f32| ((i as f32 + 0.5) / SAMPLES as f32 - 0.5) * side;
                let l = self.local(&systems, at(k % SAMPLES, WIDTH), at(k / SAMPLES, SPAN), hours);
                [byte(l.cover), byte(l.layer), byte(l.rain / 30.0), byte(l.fog)]
            })
            .collect()
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn weeks() -> Vec<Local> {
        let w = Weather { seed: 7 };
        (0..2000).map(|k| w.at((k % 13) as f32 * 2500.0 - 15_000.0, (k % 11) as f32 * 1500.0 - 7500.0, k as f32 * 0.7)).collect()
    }

    #[test]
    fn the_weather_changes_but_stays_plausible() {
        let all = weeks();
        let share = |f: fn(&Local) -> bool| all.iter().filter(|l| f(l)).count() as f32 / all.len() as f32;
        let speed = |l: &Local| l.wind[0].hypot(l.wind[1]);
        assert!(all.iter().all(|l| speed(l) < 45.0));
        assert!((0.03..0.35).contains(&share(|l| l.rain > 0.2)), "rain {}", share(|l| l.rain > 0.2));
        assert!((0.15..0.7).contains(&share(|l| l.cover < 0.4)), "clear {}", share(|l| l.cover < 0.4));
        let gale = all.iter().filter(|l| speed(l) > 17.0).count() as f32 / all.len() as f32;
        assert!((0.002..0.15).contains(&gale), "gale {gale}");
        assert!(all.iter().filter(|l| speed(l) > 20.0).all(|l| l.cover > 0.7 && l.layer > 0.8), "a gale under a blue sky");
    }

    #[test]
    fn it_is_the_same_on_both_sides_of_the_seam() {
        let w = Weather { seed: 7 };
        for k in 0..400 {
            let (z, h) = (k as f32 * 35.0 - 7000.0, k as f32 * 3.1);
            let (a, b) = (w.at(WIDTH * 0.5 - 0.01, z, h), w.at(0.01 - WIDTH * 0.5, z, h));
            assert!((a.wind[0] - b.wind[0]).abs() < 0.05 && (a.wind[1] - b.wind[1]).abs() < 0.05 && (a.cover - b.cover).abs() < 0.01, "at {h} h");
        }
    }

    #[test]
    fn the_belts_of_the_south_mirror_those_of_the_north() {
        let w = Weather { seed: 7 };
        let mean = |z: f32| {
            let all: Vec<Local> = (0..4000).map(|k| w.at(k as f32 * 13.0, z, k as f32 * 1.7)).collect();
            [0, 1].map(|a| all.iter().map(|l| l.wind[a]).sum::<f32>() / all.len() as f32)
        };
        for (z, east) in [(5500.0, 1.0), (900.0, -1.0)] {
            let (n, s) = (mean(-z), mean(z));
            assert!(n[0] * east > 1.0 && s[0] * east > 1.0, "{n:?} {s:?}");
            assert!((n[1] + s[1]).abs() < 1.6, "{n:?} {s:?}");
        }
    }

    #[test]
    fn it_varies_smoothly_in_time() {
        let w = Weather { seed: 7 };
        for k in 0..3000 {
            let h = k as f32 * 0.5;
            let (a, b) = (w.at(500.0, -2000.0, h), w.at(500.0, -2000.0, h + 0.02));
            assert!((a.wind[0] - b.wind[0]).abs() < 1.5 && (a.cover - b.cover).abs() < 0.1, "at {h} h");
        }
    }
}
