//! How often the wind passes some speeds, at places of the main islands over 400 days.
use embrume_world::weather::Weather;

fn main() {
    for seed in [21, 1, 2, 3, 4] {
        let w = Weather { seed };
        for (x, z) in [(-1200.0, -3250.0), (-1200.0, -5000.0), (8300.0, 4100.0), (6200.0, -5900.0), (-8200.0, -2300.0), (5600.0, 150.0)] {
            let speed = |h: u32| w.at(x, z, h as f32).wind;
            let v: Vec<f32> = (0..9600).map(speed).map(|[a, b]| a.hypot(b)).collect();
            // Hours less than half a day apart belong to one storm.
            let days = |t: f32| {
                let hours: Vec<usize> = (0..v.len()).filter(|h| v[*h] > t).collect();
                let storms = hours.windows(2).filter(|w| w[1] - w[0] > 12).count() + usize::from(!hours.is_empty());
                400.0 / storms.max(1) as f32
            };
            let max = v.iter().copied().fold(0.0, f32::max);
            println!(
                "seed {seed} at {x:6} {z:6}: every {:5.1} days over 15, {:5.1} over 18, {:5.1} over 21; max {max:.0}, mean {:.1}",
                days(15.0),
                days(18.0),
                days(21.0),
                v.iter().sum::<f32>() / v.len() as f32
            );
        }
    }
}
