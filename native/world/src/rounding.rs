//! Splits the edges of a mesh that stray from the round surface its normals tell of.
use std::collections::HashMap;

/// Most times an edge is halved.
const PASSES: usize = 4;
/// Cosine of the angle between two normals beyond which an edge is meant to be sharp: a
/// trunk of three sides, 120 degrees, is still to be round.
const SHARP: f32 = -0.6;

/// Height of the eye of a walker, in meters, and how far bark above it may stray per meter
/// it is higher: about two pixels on a screen 1080 pixels high.
const EYE: f32 = 1.7;
const PIXELS: f32 = 0.0024;

/// The arrays of a mesh; those of a vertex are mixed when its edge is split.
#[derive(Debug, Clone, Default)]
pub struct Rounded {
    pub positions: Vec<[f32; 3]>,
    pub normals: Vec<[f32; 3]>,
    pub uvs: Vec<[f32; 2]>,
    pub colors: Vec<[u8; 4]>,
    pub wind: Vec<[u8; 4]>,
    pub indices: Vec<u32>,
}

fn dot(a: [f32; 3], b: [f32; 3]) -> f32 {
    a[0] * b[0] + a[1] * b[1] + a[2] * b[2]
}

fn middle<const N: usize>(a: [f32; N], b: [f32; N]) -> [f32; N] {
    std::array::from_fn(|k| (a[k] + b[k]) * 0.5)
}

fn middle_byte(a: [u8; 4], b: [u8; 4]) -> [u8; 4] {
    std::array::from_fn(|k| u8::midpoint(a[k], b[k]))
}

impl Rounded {
    /// From the middle of an edge to the arc that meets both normals. The normals give its
    /// way as in Vlachos et al. (2001), "Curved PN triangles", a circle its height.
    fn bulge(&self, a: u32, b: u32) -> [f32; 3] {
        let (p, q) = (self.positions[a as usize], self.positions[b as usize]);
        let (m, n) = (self.normals[a as usize], self.normals[b as usize]);
        let cosine = dot(m, n).min(1.0);
        if !(SHARP..0.9999).contains(&cosine) {
            return [0.0; 3];
        }
        let height = 0.5 * (cosine.acos() * 0.25).tan() / (1.0 - cosine * cosine).sqrt();
        let way: [f32; 3] = std::array::from_fn(|k| q[k] - p[k]);
        let (from, to) = (dot(way, m), -dot(way, n));
        std::array::from_fn(|k| -(from * m[k] + to * n[k]) * height)
    }

    /// The vertex in the middle of an edge, if the edge strays by more than `error`, or
    /// than a walker under it can see.
    fn split(&mut self, a: u32, b: u32, error: f32, known: &mut HashMap<(u32, u32), Option<u32>>) -> Option<u32> {
        let key = (a.min(b), a.max(b));
        if let Some(found) = known.get(&key) {
            return *found;
        }
        let out = self.bulge(key.0, key.1);
        let above = (self.positions[a as usize][1] + self.positions[b as usize][1]) * 0.5 - EYE;
        let error = error.max(above * PIXELS);
        let made = (dot(out, out) > error * error).then(|| {
            let (i, j) = (key.0 as usize, key.1 as usize);
            let at = middle(self.positions[i], self.positions[j]);
            self.positions.push(std::array::from_fn(|k| at[k] + out[k]));
            let n = middle(self.normals[i], self.normals[j]);
            let length = dot(n, n).sqrt().max(1e-6);
            self.normals.push(n.map(|v| v / length));
            if !self.uvs.is_empty() {
                self.uvs.push(middle(self.uvs[i], self.uvs[j]));
            }
            self.colors.push(middle_byte(self.colors[i], self.colors[j]));
            self.wind.push(middle_byte(self.wind[i], self.wind[j]));
            self.positions.len() as u32 - 1
        });
        known.insert(key, made);
        made
    }

    fn pass(&mut self, error: f32) -> bool {
        let mut known = HashMap::new();
        let mut out = Vec::with_capacity(self.indices.len());
        for t in std::mem::take(&mut self.indices).chunks_exact(3) {
            let [a, b, c] = [t[0], t[1], t[2]];
            let cuts = [self.split(a, b, error, &mut known), self.split(b, c, error, &mut known), self.split(c, a, error, &mut known)];
            match cuts {
                [None, None, None] => out.extend([a, b, c]),
                [Some(x), Some(y), Some(z)] => out.extend([a, x, z, x, b, y, z, y, c, x, y, z]),
                [Some(x), None, None] => out.extend([a, x, c, x, b, c]),
                [None, Some(y), None] => out.extend([b, y, a, y, c, a]),
                [None, None, Some(z)] => out.extend([c, z, b, z, a, b]),
                [Some(x), Some(y), None] => out.extend([x, b, y, a, x, y, a, y, c]),
                [None, Some(y), Some(z)] => out.extend([y, c, z, b, y, z, b, z, a]),
                [Some(x), None, Some(z)] => out.extend([z, a, x, c, z, x, c, x, b]),
            }
        }
        self.indices = out;
        known.values().any(Option::is_some)
    }

    /// Halves the edges that stray by more than `error` meters, less strictly high above. Edges with the same ends
    /// get the same middle, so that the seams of the texture stay closed.
    pub fn round(&mut self, error: f32) {
        for _ in 0..PASSES {
            if !self.pass(error) {
                break;
            }
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    /// An open tube of `sides` sides with a seam in its texture coordinates.
    fn tube(sides: u32, radius: f32) -> Rounded {
        let mut t = Rounded::default();
        for y in [0.0, 1.5] {
            for k in 0..=sides {
                let (s, c) = ((k % sides) as f32 / sides as f32 * std::f32::consts::TAU).sin_cos();
                t.positions.push([c * radius, y, s * radius]);
                t.normals.push([c, 0.0, s]);
                t.uvs.push([k as f32 / sides as f32, y]);
                t.colors.push([255; 4]);
                t.wind.push([(y * 100.0) as u8, 0, 0, 7]);
            }
        }
        for k in 0..sides {
            let (a, b) = (k, k + sides + 1);
            t.indices.extend([a, b, a + 1, a + 1, b, b + 1]);
        }
        t
    }

    /// Farthest the middle of an edge lies from the tube.
    fn stray(t: &Rounded, radius: f32) -> f32 {
        let gap = |a: u32, b: u32| {
            let m = middle(t.positions[a as usize], t.positions[b as usize]);
            (radius - m[0].hypot(m[2])).abs()
        };
        t.indices.chunks_exact(3).flat_map(|i| [gap(i[0], i[1]), gap(i[1], i[2]), gap(i[2], i[0])]).fold(0.0, f32::max)
    }

    #[test]
    fn a_trunk_becomes_round() {
        for sides in [3, 5, 8] {
            let mut t = tube(sides, 0.4);
            assert!(stray(&t, 0.4) > 0.03);
            t.round(0.003);
            assert!(stray(&t, 0.4) < 0.0031, "{}", stray(&t, 0.4));
            assert!(t.positions.iter().all(|p| (p[0].hypot(p[2]) - 0.4).abs() < 0.0001));
            assert!([t.normals.len(), t.uvs.len(), t.colors.len(), t.wind.len()].iter().all(|n| *n == t.positions.len()));
        }
    }

    #[test]
    fn what_is_far_above_stays() {
        let mut t = tube(8, 0.02);
        t.positions.iter_mut().for_each(|p| p[1] += 12.0);
        let count = t.indices.len();
        t.round(0.0001);
        assert_eq!(t.indices.len(), count);
    }

    #[test]
    fn no_edge_opens() {
        let mut t = tube(8, 0.4);
        t.round(0.003);
        let key = |i: u32| t.positions[i as usize].map(f32::to_bits);
        let mut edges: HashMap<_, i32> = HashMap::new();
        for i in t.indices.chunks_exact(3) {
            for (a, b) in [(i[0], i[1]), (i[1], i[2]), (i[2], i[0])] {
                *edges.entry((key(a), key(b))).or_default() += 1;
            }
        }
        // Only the two rims have edges with a face on one side.
        for ((a, b), n) in &edges {
            let rim = a[1] == b[1] && [0.0_f32, 1.5].contains(&f32::from_bits(a[1]));
            assert!(*n == 1 && (rim || edges.contains_key(&(*b, *a))));
        }
    }

    #[test]
    fn flat_and_sharp_stay() {
        let mut t = tube(8, 0.4);
        let count = t.indices.len();
        t.round(0.1);
        assert_eq!(t.indices.len(), count);
        // The two faces of a blade.
        let mut blade = tube(2, 0.4);
        let count = blade.indices.len();
        blade.round(0.003);
        assert_eq!(blade.indices.len(), count);
    }
}
