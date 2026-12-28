//! Motion matching: which captured moment suits the posture of now and the way to go.
//!
//! After S. Clavet, Motion Matching and The Road to Next-Gen Animation (GDC 2016), and
//! D. Holden et al., Learned Motion Matching (SIGGRAPH 2020), whose basic form this is.
use glam::{Vec2, Vec3};

use crate::library::Library;
use crate::mover::JOIN;

/// Numbers that describe a moment: how both feet join, speed of the hips, how much of what comes
/// at once is poor, then the path and the heading at three moments to come; the rest is empty.
pub const WIDE: usize = 24;
const BAD: usize = 9;
const TO_COME: usize = 10;
/// Moments ahead at which the path is compared, in seconds.
pub const AHEAD: [f32; 3] = [0.2, 0.45, 0.8];
/// Weight of each group of numbers.
const FEET: f32 = 1.5;
const HIPS: f32 = 1.0;
const PATH: f32 = 1.4;
const HEADING: f32 = 1.2;
/// Weight of poor frames, and over how many frames they are counted.
const POOR: f32 = 2.5;
const SOON: usize = 9;

pub type Moment = [f32; WIDE];

/// The way to go, seen from the root: places and headings at the moments of `AHEAD`.
#[derive(Debug, Clone, Copy, Default)]
pub struct Way {
    pub at: [Vec2; 3],
    pub heading: [Vec2; 3],
}

pub struct Index {
    moments: Vec<Moment>,
    /// Frame of the library and clip of each moment.
    pub frames: Vec<(u32, u16)>,
    /// Moment of each frame of the library, or `u32::MAX`.
    of_frame: Vec<u32>,
    mean: Moment,
    scale: Moment,
}

/// Where the root of a clip is after `seconds` from a frame, and its heading there.
fn onward(library: &Library, clip: usize, frame: usize, seconds: f32) -> (Vec2, Vec2) {
    let c = &library.clips[clip];
    let (mut at, mut yaw) = (Vec2::ZERO, 0.0_f32);
    let mut k = frame - c.first;
    for _ in 0..(seconds * library.rate).round() as usize {
        let p = library.pace(c.first + k);
        let (s, o) = yaw.sin_cos();
        at += Vec2::new(p.x * o + p.y * s, p.y * o - p.x * s) / library.rate;
        yaw += p.z / library.rate;
        k = if k + 1 < c.count { k + 1 } else if c.round { 1 } else { k };
    }
    (at, Vec2::new(yaw.sin(), yaw.cos()))
}

fn put(to: &mut Moment, from: usize, values: &[f32]) {
    to[from..from + values.len()].copy_from_slice(values);
}

impl Index {
    pub fn new(library: &Library) -> Self {
        let balls = [library.parts.legs[0][3], library.parts.legs[1][3], library.parts.pelvis];
        let mut moments = Vec::new();
        let mut frames = Vec::new();
        let mut of_frame = vec![u32::MAX; library.clips.iter().map(|c| c.count).sum()];
        for (c, clip) in library.clips.iter().enumerate().filter(|(_, c)| c.kind != "deed") {
            let places: Vec<Vec<Vec3>> = (clip.first..clip.first + clip.count).map(|f| library.places(f, &balls)).collect();
            // Without a path to come, the last moments of a clip cannot be compared.
            let last = if clip.round { clip.count - 1 } else { clip.count.saturating_sub((AHEAD[2] * library.rate) as usize + 1) };
            for k in 0..last {
                let next = if k + 1 < clip.count { k + 1 } else { 1 };
                let mut m = [0.0; WIDE];
                let pace = library.pace(clip.first + k);
                for (j, at) in places[k].iter().enumerate() {
                    let root = Vec3::new(pace.x, 0.0, pace.y) + pace.z * Vec3::Y.cross(*at);
                    let speed = (places[next][j] - *at) * library.rate + root;
                    // How far a foot drifts while a join fades out, after D. Holden,
                    // Inertialization Transition Cost (2022): one number for its place and speed.
                    let y = 2.0 * std::f32::consts::LN_2 / JOIN;
                    let v = if j < 2 { *at * 2.0 / y + speed / (y * y) } else { speed };
                    put(&mut m, 3 * j, &v.to_array());
                }
                for (j, s) in AHEAD.iter().enumerate() {
                    let (at, heading) = onward(library, c, clip.first + k, *s);
                    put(&mut m, TO_COME + 4 * j, &[at.x, at.y, heading.x, heading.y]);
                }
                let soon = k..(k + SOON).min(clip.count);
                m[BAD] = soon.filter(|j| library.poor(clip.first + j)).count() as f32 / SOON as f32;
                of_frame[clip.first + k] = moments.len() as u32;
                moments.push(m);
                frames.push(((clip.first + k) as u32, c as u16));
            }
        }
        let (mean, scale) = measure(&moments);
        for m in &mut moments {
            for k in 0..WIDE {
                m[k] = (m[k] - mean[k]) * scale[k];
            }
        }
        Self { moments, frames, of_frame, mean, scale }
    }

    /// The moment nearest to a frame of the library that can be compared.
    pub fn of(&self, frame: usize) -> Option<usize> {
        self.of_frame.get(frame).filter(|m| **m != u32::MAX).map(|m| *m as usize)
    }

    /// The posture of a moment going another way.
    pub fn question(&self, posture: usize, way: &Way) -> Moment {
        let mut q = self.moments[posture];
        q[BAD] = 0.0;
        for j in 0..3 {
            let v = [way.at[j].x, way.at[j].y, way.heading[j].x, way.heading[j].y];
            for (i, x) in v.iter().enumerate() {
                let k = TO_COME + 4 * j + i;
                q[k] = (x - self.mean[k]) * self.scale[k];
            }
        }
        q
    }

    pub fn cost(&self, moment: usize, question: &Moment) -> f32 {
        distance(&self.moments[moment], question)
    }

    /// The moment that suits best, of all clips or one, if any is better than `least`.
    pub fn search(&self, question: &Moment, mut least: f32, only: Option<usize>) -> Option<(usize, f32)> {
        let mut best = None;
        for (k, m) in self.moments.iter().enumerate() {
            if only.is_some_and(|c| c != self.frames[k].1 as usize) {
                continue;
            }
            let d = distance(m, question);
            if d < least {
                least = d;
                best = Some(k);
            }
        }
        best.map(|k| (k, least))
    }
}

fn distance(a: &Moment, b: &Moment) -> f32 {
    let mut sum = [0.0_f32; 4];
    for (x, y) in a.as_chunks::<4>().0.iter().zip(b.as_chunks::<4>().0) {
        for k in 0..4 {
            let d = x[k] - y[k];
            sum[k] += d * d;
        }
    }
    sum.iter().sum()
}

/// Mean of each number, and what brings its group to one spread and to its weight.
fn measure(moments: &[Moment]) -> (Moment, Moment) {
    let n = moments.len().max(1) as f32;
    let mut mean = [0.0; WIDE];
    let mut spread = [0.0; WIDE];
    for m in moments {
        for k in 0..WIDE {
            mean[k] += m[k] / n;
        }
    }
    for m in moments {
        for k in 0..WIDE {
            spread[k] += (m[k] - mean[k]).powi(2) / n;
        }
    }
    let mut scale = [0.0; WIDE];
    let mut group = |of: &[usize], weight: f32| {
        let s = (of.iter().map(|k| spread[*k]).sum::<f32>() / of.len() as f32).sqrt().max(1e-3);
        for k in of {
            scale[*k] = weight / s;
        }
    };
    group(&[0, 1, 2], FEET);
    group(&[3, 4, 5], FEET);
    group(&[6, 7, 8], HIPS);
    for j in [TO_COME, TO_COME + 4, TO_COME + 8] {
        group(&[j, j + 1], PATH);
        group(&[j + 2, j + 3], HEADING);
    }
    (mean[BAD], scale[BAD]) = (0.0, POOR);
    (mean, scale)
}
