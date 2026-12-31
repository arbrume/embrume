//! Limbs of two bones, thigh and calf or arm and forearm, bent so that their end reaches a goal.
use glam::{Quat, Vec3};

/// The turning by the shortest way from one direction to another.
pub fn shortest(from: Vec3, to: Vec3) -> Quat {
    let (a, b) = (from.normalize_or(Vec3::Y), to.normalize_or(Vec3::Y));
    Quat::from_rotation_arc(a, b)
}

/// How far a limb of length `long` goes for a goal at `far`: it straightens softly near its end.
pub fn soft(far: f32, long: f32) -> f32 {
    let start = long * 0.988;
    let rest = long * 0.9995 - start;
    if far <= start { far } else { start + rest * (1.0 - (-(far - start) / rest).exp()) }
}

/// What to turn the upper and the lower bone by, in the space of the points, so that the end
/// comes to `goal`. The middle joint stays on its side; `side` decides when the limb is straight.
pub fn bend(root: Vec3, middle: Vec3, end: Vec3, goal: Vec3, side: Vec3) -> (Quat, Quat) {
    bend_towards(root, middle, end, goal, side, 0.08)
}

/// The same, with how much `side` counts against the side on which the middle joint is.
pub fn bend_towards(root: Vec3, middle: Vec3, end: Vec3, goal: Vec3, side: Vec3, firm: f32) -> (Quat, Quat) {
    let (a, b) = (root.distance(middle), middle.distance(end));
    let way = goal - root;
    let far = way.length().max(1e-4);
    let unit = way / far;
    let far = soft(far, a + b).max((a - b).abs() + 1e-3);
    let out = middle - root;
    let out = out - unit * out.dot(unit) + side.normalize_or_zero() * (a * firm);
    let out = (out - unit * out.dot(unit)).normalize_or(unit.any_orthonormal_vector());
    let along = (a * a - b * b + far * far) / (2.0 * far);
    let bent = root + unit * along + out * (a * a - along * along).max(0.0).sqrt();
    let goal = root + unit * far;
    let upper = shortest(middle - root, bent - root);
    let lower = shortest(upper * (end - middle), goal - bent) * upper;
    (upper, lower)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn a_limb_reaches_what_is_near_and_points_at_what_is_far() {
        let (hip, knee, ankle) = (Vec3::new(0.0, 1.0, 0.0), Vec3::new(0.0, 0.55, 0.03), Vec3::new(0.0, 0.1, 0.0));
        for goal in [Vec3::new(0.1, 0.3, 0.3), Vec3::new(-0.2, 0.4, -0.3), Vec3::new(0.0, 0.2, 0.0), Vec3::new(0.0, -2.0, 1.0)] {
            let (u, l) = bend(hip, knee, ankle, goal, Vec3::Z);
            let k = hip + u * (knee - hip);
            let e = k + l * (ankle - knee);
            let near = (goal - hip).length() < 0.85;
            assert!(!near || e.distance(goal) < 1e-3, "{e} for {goal}");
            assert!((e - hip).normalize().dot((goal - hip).normalize()) > 0.999);
            assert!((k - hip).z >= (goal - hip).normalize().z * 0.3 - 0.2);
        }
    }

    #[test]
    fn straightening_is_smooth_and_never_overreaches() {
        let mut last = 0.0;
        for k in 0..300 {
            let s = soft(k as f32 * 0.005, 0.9);
            assert!(s >= last && s < 0.9 && s - last < 0.0051);
            last = s;
        }
    }
}
