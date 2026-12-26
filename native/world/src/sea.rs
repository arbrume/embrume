//! The sea surface: a sum of trochoidal waves whose heights follow the wind.
//!
//! The wave vectors never change, so that nothing jumps when the wind turns; the amplitudes
//! relax towards the JONSWAP spectrum (Hasselmann et al. 1973) of the present wind.
use std::f32::consts::{PI, TAU};

use crate::grid::{WIDTH, draw, smoothstep};

/// Number of waves, as in `shaders/sea.gdshader`.
pub const WAVES: usize = 60;
const GRAVITY: f32 = 9.81;
/// Fetch between the islands, in meters.
const FETCH: f32 = 60_000.0;
/// Wavelengths of the shortest and the longest wave, in meters.
const LENGTHS: [f32; 2] = [2.2, 110.0];
/// Directions per wavelength.
const FAN: usize = 5;

#[derive(Debug, Clone, Copy, Default)]
pub struct Wave {
    /// Wave vector, in radians per meter.
    pub k: [f32; 2],
    pub omega: f32,
    pub phase: f32,
    /// Range of angular frequencies it stands for.
    band: f32,
    /// Amplitude now, in meters.
    pub amplitude: f32,
}

#[derive(Debug, Clone)]
pub struct Sea {
    pub waves: [Wave; WAVES],
}

/// JONSWAP energy density at `omega` for a wind speed at 10 m.
fn spectrum(omega: f32, wind: f32) -> f32 {
    let u = wind.max(0.5);
    // A light wind has fetch enough for a fully developed sea (Pierson and Moskowitz 1964).
    let peak = (22.0 * (GRAVITY * GRAVITY / (u * FETCH)).cbrt()).max(0.86 * GRAVITY / u);
    let alpha = (0.076 * (u * u / (FETCH * GRAVITY)).powf(0.22)).max(0.0081);
    let sigma = if omega <= peak { 0.07 } else { 0.09 };
    let r = (-(omega - peak).powi(2) / (2.0 * (sigma * peak).powi(2))).exp();
    alpha * GRAVITY * GRAVITY / omega.powi(5) * (-1.25 * (peak / omega).powi(4)).exp() * 3.3_f32.powf(r)
}

impl Default for Sea {
    fn default() -> Self {
        Self::new()
    }
}

impl Sea {
    #[must_use]
    pub fn new() -> Self {
        let lengths = WAVES / FAN;
        let ratio = LENGTHS[1] / LENGTHS[0];
        let omega_at = |u: f32| (GRAVITY * TAU / (LENGTHS[0] * ratio.powf(u))).sqrt();
        let waves = std::array::from_fn(|n| {
            let (ring, spoke) = (n / FAN, n % FAN);
            let d = |c: u32| draw(n as i32, 0, 500 + c);
            let u = (ring as f32 + 0.15 + 0.7 * d(0)) / lengths as f32;
            let omega = omega_at(u);
            let k = omega * omega / GRAVITY;
            // Each ring is turned by the golden ratio, so that no direction is favoured.
            let angle = (spoke as f32 + 0.5 * d(1)) / FAN as f32 * TAU + ring as f32 * 0.618 * TAU;
            // A whole number of waves goes around the world, so that the sea closes at its seam.
            let turns = (k * angle.cos() * WIDTH / TAU).round();
            let k = [turns * TAU / WIDTH, k * angle.sin()];
            let omega = (GRAVITY * k[0].hypot(k[1])).sqrt();
            let band = omega_at(ring as f32 / lengths as f32) - omega_at((ring + 1) as f32 / lengths as f32);
            Wave { k, omega, phase: TAU * d(2), band, amplitude: 0.0 }
        });
        Self { waves }
    }

    /// Lets the waves grow or decay for `seconds` under a wind in meters per second.
    pub fn blow(&mut self, wind: [f32; 2], seconds: f32) {
        let speed = wind[0].hypot(wind[1]);
        let share = |w: &Wave| {
            let k = w.k[0].hypot(w.k[1]);
            let c = (w.k[0] * wind[0] + w.k[1] * wind[1]) / (k * speed.max(0.01));
            // A cosine-squared fan about the wind, and a little sea from everywhere.
            0.97 * c.max(0.0).powi(2) + 0.03
        };
        let rings: Vec<f32> = self.waves.chunks(FAN).map(|r| r.iter().map(share).sum()).collect();
        for (n, w) in self.waves.iter_mut().enumerate() {
            let energy = spectrum(w.omega, speed) * w.band * share(w) / rings[n / FAN];
            let aim = (2.0 * energy).sqrt();
            // Long waves take longer to rise and to die.
            let time = 25.0 + 260.0 / w.omega.powi(2);
            w.amplitude += (aim - w.amplitude) * (1.0 - (-seconds / time).exp());
        }
    }

    /// Mean height of the highest third of the waves.
    #[must_use]
    pub fn significant_height(&self) -> f32 {
        4.0 * self.waves.iter().map(|w| 0.5 * w.amplitude * w.amplitude).sum::<f32>().sqrt()
    }

    /// Share of a wave left over water of depth `depth`: waves feel the floor and break.
    #[must_use]
    pub fn shoal(k: f32, depth: f32) -> f32 {
        (k * depth.max(0.0) * 1.6).tanh()
    }

    fn displacement(&self, x: f32, z: f32, depth: f32, t: f32) -> [f32; 3] {
        let mut d = [0.0; 3];
        for w in self.waves.iter().filter(|w| w.amplitude > 1e-4) {
            let k = w.k[0].hypot(w.k[1]);
            let a = w.amplitude * Self::shoal(k, depth);
            let (s, c) = (w.k[0] * x + w.k[1] * z - w.omega * t + w.phase).sin_cos();
            d[0] -= w.k[0] / k * a * s;
            d[1] += a * c;
            d[2] -= w.k[1] / k * a * s;
        }
        d
    }

    /// How high the waves lift a plate of `radius` meters: it rides the long ones and lies on
    /// the short ones. As `heave` in `shaders/ice.gdshader`.
    #[must_use]
    pub fn heave(&self, x: f32, z: f32, depth: f32, radius: f32, t: f32) -> f32 {
        let of = |w: &Wave| {
            let k = w.k[0].hypot(w.k[1]);
            let a = w.amplitude * Self::shoal(k, depth) * smoothstep(2.2, 0.6, k * radius);
            a * (w.k[0] * x + w.k[1] * z - w.omega * t + w.phase).cos()
        };
        self.waves.iter().map(of).sum()
    }

    /// Height of the surface over a place, whose water moved there from elsewhere.
    #[must_use]
    pub fn height(&self, x: f32, z: f32, depth: f32, t: f32) -> f32 {
        let (mut px, mut pz) = (x, z);
        for _ in 0..3 {
            let d = self.displacement(px, pz, depth, t);
            (px, pz) = (x - d[0], z - d[2]);
        }
        self.displacement(px, pz, depth, t)[1]
    }
}

/// Compass bearing the wind blows from.
#[must_use]
pub fn bearing(wind: [f32; 2]) -> f32 {
    (wind[0].atan2(-wind[1]) + PI).to_degrees().rem_euclid(360.0)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn a_gale_raises_the_sea_and_a_calm_lets_it_fall() {
        let mut sea = Sea::new();
        sea.blow([15.0, 0.0], 5000.0);
        let high = sea.significant_height();
        assert!((2.0..4.5).contains(&high), "{high} m");
        sea.blow([2.0, 0.0], 5000.0);
        assert!(sea.significant_height() < 0.4);
    }

    #[test]
    fn waves_run_with_the_wind() {
        let mut sea = Sea::new();
        sea.blow([10.0, 0.0], 1000.0);
        let along = |s: f32| sea.waves.iter().filter(|w| w.k[0] * s > 0.0).map(|w| w.amplitude.powi(2)).sum::<f32>();
        assert!(along(1.0) > 10.0 * along(-1.0));
    }

    #[test]
    fn the_sea_closes_around_the_world() {
        let mut sea = Sea::new();
        sea.blow([12.0, 3.0], 5000.0);
        for k in 0..500 {
            let (d, z, t) = (k as f32 * 0.13 - 30.0, k as f32 * 17.0 - 4000.0, k as f32 * 1.7);
            let (a, b) = (sea.height(WIDTH * 0.5 + d, z, 90.0, t), sea.height(d - WIDTH * 0.5, z, 90.0, t));
            assert!((a - b).abs() < 0.01, "{a} and {b} m");
        }
    }

    #[test]
    fn a_wind_from_the_west_is_reported_as_270() {
        assert!((bearing([5.0, 0.0]) - 270.0).abs() < 0.01);
    }
}
