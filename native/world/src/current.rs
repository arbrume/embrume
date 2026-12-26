//! The currents of the sea. With the winds they make the way around the world shorter towards the
//! poles, as on a sphere: the time it takes falls with the cosine of the latitude.
use crate::climate::latitude;
use crate::grid::smoothstep;
use crate::weather::belt;

/// Speed over the ground of the sailing boat before the wind on the equator, in meters per second,
/// chosen by eye.
pub const PACE: f32 = 1.45;
/// Its speed over still water before a steady wind, both in meters per second, as the part
/// `downwind` of `game/checks/round.gd` measures it.
const SAILING: [(f32, f32); 7] = [(0.0, 0.0), (4.0, 0.73), (6.0, 1.15), (8.0, 1.69), (10.0, 2.33), (12.0, 3.04), (30.0, 6.0)];

/// Speed of the sailing boat through the water before a wind over that water.
#[must_use]
pub fn sailing(wind: f32) -> f32 {
    let k = SAILING.iter().rposition(|p| p.0 <= wind).unwrap_or(0).min(SAILING.len() - 2);
    let (a, b) = (SAILING[k], SAILING[k + 1]);
    a.1 + (b.1 - a.1) * ((wind - a.0) / (b.0 - a.0)).clamp(0.0, 1.0)
}

/// Current of the open sea towards the east at a latitude, in meters per second. It runs with the
/// trades to the west in the warm belt and with the west winds to the east beyond, the same in
/// both halves of the world, and dies under the pack ice.
#[must_use]
pub fn eastward(lat: f32) -> f32 {
    let lat = lat.abs();
    let (wind, pace) = (belt(lat).abs(), PACE / lat.to_radians().cos());
    // The faster the water runs, the less wind the sail feels.
    let (mut need, mut high) = (0.0_f32, pace);
    for _ in 0..16 {
        let middle = 0.5 * (need + high);
        if middle + sailing((wind - middle).max(0.0)) < pace { need = middle } else { high = middle }
    }
    let trades = 1.0 - smoothstep(21.0, 29.0, lat);
    let west_winds = smoothstep(33.0, 43.0, lat) * (1.0 - smoothstep(69.0, 76.0, lat));
    need * (west_winds - trades)
}

/// Current at a place over a depth of water, in meters per second towards the east: the shallows
/// hold it back.
#[must_use]
pub fn at(z: f32, depth: f32) -> f32 {
    eastward(latitude(z)) * smoothstep(3.0, 30.0, depth)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn the_way_around_shrinks_with_the_cosine_of_the_latitude() {
        for lat in [0.0_f32, 8.0, 15.0, 20.0, 45.0, 50.0, 55.0, 60.0, 65.0, 68.0] {
            let speed = eastward(lat).abs() + sailing(belt(lat).abs() - eastward(lat).abs());
            assert!((speed * lat.to_radians().cos() / PACE - 1.0).abs() < 0.02, "{speed} m/s at {lat} degrees");
            assert_eq!(eastward(lat), eastward(-lat));
            assert!(eastward(lat) * belt(lat) > 0.0, "the current runs with the wind at {lat} degrees");
        }
        assert_eq!(eastward(31.0), 0.0);
        assert_eq!(eastward(78.0), 0.0);
        assert_eq!(at(-5000.0, 1.0), 0.0);
    }
}
