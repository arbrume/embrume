//! Critically damped springs: values that come to rest without a jump, whatever the frame rate.
use std::f32::consts::LN_2;

use glam::{Quat, Vec3};

/// Turning as a vector: its axis times its angle, the short way round.
pub fn log(q: Quat) -> Vec3 {
    let q = if q.w < 0.0 { -q } else { q };
    let v = Vec3::new(q.x, q.y, q.z);
    let n = v.length();
    if n < 1e-7 { v * 2.0 } else { v * (2.0 * n.atan2(q.w) / n) }
}

pub fn exp(v: Vec3) -> Quat {
    Quat::from_scaled_axis(v)
}

/// An offset that fades: half of it is gone after about `half` seconds.
#[derive(Debug, Clone, Copy, Default)]
pub struct Fading {
    pub at: Vec3,
    pub speed: Vec3,
}

impl Fading {
    pub fn advance(&mut self, half: f32, dt: f32) {
        let y = 2.0 * LN_2 / half.max(1e-4);
        let j = self.speed + self.at * y;
        let e = (-y * dt).exp();
        self.at = e * (self.at + j * dt);
        self.speed = e * (self.speed - j * y * dt);
    }
}

/// A number that follows a goal which itself moves at `pace`.
#[derive(Debug, Clone, Copy, Default)]
pub struct Following {
    pub at: f32,
    pub speed: f32,
}

impl Following {
    pub fn advance(&mut self, goal: f32, pace: f32, half: f32, dt: f32) {
        let y = 2.0 * LN_2 / half.max(1e-4);
        let (gap, rate) = (self.at - goal, self.speed - pace);
        let j = rate + gap * y;
        let e = (-y * dt).exp();
        self.at = goal + pace * dt + e * (gap + j * dt);
        self.speed = pace + e * (rate - j * y * dt);
    }
}

/// Share of the way to go in `dt`, when half of what is left takes `half` seconds.
pub fn share(half: f32, dt: f32) -> f32 {
    1.0 - (-LN_2 * dt / half.max(1e-4)).exp()
}

pub fn smooth(x: f32) -> f32 {
    let x = x.clamp(0.0, 1.0);
    x * x * (3.0 - 2.0 * x)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn an_offset_fades_the_same_at_any_frame_rate() {
        let mut a = Fading { at: Vec3::X, speed: Vec3::Y };
        let mut b = a;
        a.advance(0.1, 0.2);
        for _ in 0..20 {
            b.advance(0.1, 0.01);
        }
        assert!(a.at.distance(b.at) < 1e-4 && a.at.length() < 0.5);
    }

    #[test]
    fn a_follower_keeps_up_with_a_steady_goal() {
        let mut f = Following::default();
        for k in 0..200 {
            f.advance(k as f32 * 0.01 * 2.0, 2.0, 0.08, 0.01);
        }
        assert!((f.at - 4.0).abs() < 0.01, "{}", f.at);
    }

    #[test]
    fn log_and_exp_undo_each_other() {
        let q = Quat::from_rotation_y(2.0) * Quat::from_rotation_x(0.4);
        assert!(exp(log(q)).angle_between(q) < 1e-3 && exp(log(-q)).angle_between(q) < 1e-3);
    }
}
