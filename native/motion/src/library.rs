//! The captured movements (`tools/gait.py`), and how they fit a person of another build.
use std::collections::HashMap;

use glam::{Mat3, Quat, Vec3};
use serde::Deserialize;

use crate::limbs::shortest;

pub type Failure = Box<dyn std::error::Error + Send + Sync>;

#[derive(Debug, Clone, Deserialize)]
pub struct Clip {
    pub name: String,
    /// `walk`, `run` and `stand` are for getting about, `deed` for the rest.
    pub kind: String,
    /// Whether the end joins the start.
    pub round: bool,
    /// Whether it carries the person along: a leap aside, a stagger.
    #[serde(default)]
    pub travels: bool,
    /// The way it goes for each meter of it in the air.
    #[serde(default)]
    pub flight: f32,
    pub first: usize,
    pub count: usize,
}

#[derive(Deserialize)]
struct Head {
    rate: f32,
    bones: Vec<String>,
    parents: Vec<i32>,
    rest: HashMap<String, [f32; 3]>,
    hands: HashMap<String, HashMap<String, [f32; 4]>>,
    clips: Vec<Clip>,
}

/// Places of the bones the mover asks for by name.
#[derive(Debug, Clone, Copy)]
pub struct Parts {
    pub pelvis: usize,
    pub spine: [usize; 3],
    pub neck: usize,
    pub head: usize,
    /// Thigh, calf, foot and ball of the left and the right leg.
    pub legs: [[usize; 4]; 2],
    /// Upper arm, forearm and hand of the left and the right.
    pub arms: [[usize; 3]; 2],
}

/// A posture: turns of the bones to their parents, and the pelvis as seen from the root.
#[derive(Debug, Clone, Default)]
pub struct Pose {
    pub turns: Vec<Quat>,
    pub hips: Vec3,
}

/// What goes with a posture: speed of the root (sideways, ahead), its turning, resting feet.
#[derive(Debug, Clone, Copy, Default)]
pub struct Going {
    pub pace: Vec3,
    pub feet: [bool; 2],
}

pub struct Library {
    pub rate: f32,
    pub bones: Vec<String>,
    /// The parent of each bone; the pelvis comes first and is its own.
    pub parents: Vec<usize>,
    pub rest: HashMap<String, Vec3>,
    pub hands: HashMap<String, HashMap<String, Quat>>,
    pub clips: Vec<Clip>,
    pub parts: Parts,
    turns: Vec<[i16; 4]>,
    hips: Vec<Vec3>,
    roots: Vec<Vec3>,
    feet: Vec<u8>,
}

fn vectors(bytes: &[u8]) -> Vec<Vec3> {
    let float = |b: &[u8]| f32::from_le_bytes([b[0], b[1], b[2], b[3]]);
    bytes.chunks_exact(12).map(|c| Vec3::new(float(c), float(&c[4..]), float(&c[8..]))).collect()
}

impl Library {
    pub fn read(bytes: &[u8]) -> Result<Self, Failure> {
        let short = "the file of movements is cut short";
        if bytes.get(..8) != Some(b"EMBMOVE1") {
            return Err("not a file of movements".into());
        }
        let size = bytes.get(8..12).ok_or(short)?;
        let size = u32::from_le_bytes([size[0], size[1], size[2], size[3]]) as usize;
        let head: Head = serde_json::from_slice(bytes.get(12..12 + size).ok_or(short)?)?;
        let frames: usize = head.clips.iter().map(|c| c.count).sum();
        let n = head.bones.len();
        let mut from = 12 + size;
        let mut part = |long: usize| {
            from += long;
            bytes.get(from - long..from).ok_or(short)
        };
        let turns = part(frames * n * 8)?.chunks_exact(8).map(|c| [0, 2, 4, 6].map(|k| i16::from_le_bytes([c[k], c[k + 1]]))).collect();
        let (hips, roots) = (vectors(part(frames * 12)?), vectors(part(frames * 12)?));
        let feet = part(frames)?.to_vec();
        let of = |name: &str| head.bones.iter().position(|b| b == name).ok_or_else(|| format!("no bone {name}"));
        let both = |names: &[&str]| -> Result<Vec<Vec<usize>>, Failure> {
            ["_l", "_r"].iter().map(|e| names.iter().map(|b| Ok(of(&format!("{b}{e}"))?)).collect()).collect()
        };
        let legs = both(&["thigh", "calf", "foot", "ball"])?;
        let arms = both(&["upperarm", "lowerarm", "hand"])?;
        let parts = Parts {
            pelvis: of("pelvis")?,
            spine: [of("spine_01")?, of("spine_02")?, of("spine_03")?],
            neck: of("neck_01")?,
            head: of("head")?,
            legs: [0, 1].map(|s| [0, 1, 2, 3].map(|k| legs[s][k])),
            arms: [0, 1].map(|s| [0, 1, 2].map(|k| arms[s][k])),
        };
        let parents: Vec<usize> = head.parents.iter().map(|p| usize::try_from(*p).unwrap_or(0)).collect();
        if parents.len() != n || parents.iter().enumerate().any(|(k, p)| k > 0 && *p >= k) {
            return Err("the bones are out of order".into());
        }
        let quat = |q: &[f32; 4]| Quat::from_array(*q).normalize();
        Ok(Self {
            rate: head.rate,
            parents,
            rest: head.rest.iter().map(|(k, v)| (k.clone(), Vec3::from_array(*v))).collect(),
            hands: head.hands.iter().map(|(k, h)| (k.clone(), h.iter().map(|(b, q)| (b.clone(), quat(q))).collect())).collect(),
            clips: head.clips,
            bones: head.bones,
            parts,
            turns,
            hips,
            roots,
            feet,
        })
    }

    pub fn clip(&self, name: &str) -> Option<usize> {
        self.clips.iter().position(|c| c.name == name)
    }

    pub fn seconds(&self, clip: usize) -> f32 {
        (self.clips[clip].count - 1) as f32 / self.rate
    }

    /// Mean speed ahead of a walk or a run that goes round, 0 for the other clips.
    pub fn steady(&self, clip: usize) -> f32 {
        let c = &self.clips[clip];
        if !c.round || !matches!(c.kind.as_str(), "walk" | "run") {
            return 0.0;
        }
        self.roots[c.first..c.first + c.count].iter().map(|r| r.y).sum::<f32>() / c.count as f32
    }

    fn turn(&self, frame: usize, bone: usize) -> Quat {
        let [x, y, z, w] = self.turns[frame * self.bones.len() + bone].map(f32::from);
        Quat::from_xyzw(x, y, z, w).normalize()
    }

    /// The two frames about a moment of a clip, and the way between them.
    fn around(&self, clip: usize, at: f32) -> (usize, usize, f32) {
        let c = &self.clips[clip];
        let last = (c.count - 1) as f32;
        let x = at * self.rate;
        let x = if c.round && last > 0.0 { x.rem_euclid(last) } else { x.clamp(0.0, last) };
        let k = x as usize;
        (c.first + k, c.first + (k + 1).min(c.count - 1), x.fract())
    }

    pub fn frame(&self, clip: usize, at: f32) -> usize {
        let (a, b, share) = self.around(clip, at);
        if share < 0.5 { a } else { b }
    }

    pub fn sample(&self, clip: usize, at: f32, to: &mut Pose) -> Going {
        let (a, b, share) = self.around(clip, at);
        to.turns.clear();
        to.turns.extend((0..self.bones.len()).map(|k| self.turn(a, k).lerp(self.turn(b, k), share)));
        to.hips = self.hips[a].lerp(self.hips[b], share);
        let feet = self.feet[if share < 0.5 { a } else { b }];
        Going { pace: self.roots[a].lerp(self.roots[b], share), feet: [feet & 1 != 0, feet & 2 != 0] }
    }

    pub fn pace(&self, frame: usize) -> Vec3 {
        self.roots[frame]
    }

    /// Whether a frame is marked as poorly captured: a foot jumps or glides.
    pub fn poor(&self, frame: usize) -> bool {
        self.feet[frame] & 4 != 0
    }

    /// Places of the bones asked for, seen from the root, in a frame.
    pub fn places(&self, frame: usize, wanted: &[usize]) -> Vec<Vec3> {
        let rest = |k: usize| self.rest[&self.bones[k]];
        wanted
            .iter()
            .map(|&bone| {
                let mut k = bone;
                let mut at = Vec3::ZERO;
                while k != 0 {
                    let p = self.parents[k];
                    at = self.turn(frame, p) * (rest(k) - rest(p) + at);
                    k = p;
                }
                self.hips[frame] + at
            })
            .collect()
    }
}

/// One person: the build, and what fits the captured turns to it.
pub struct Build {
    /// Places of the bones from their parents.
    pub offsets: Vec<Vec3>,
    /// Length of the legs, as a share of those of the captured movements.
    pub ratio: f32,
    /// Height of the ball of the foot when standing.
    pub sole: f32,
    before: Vec<Quat>,
    after: Vec<Quat>,
}

fn axes(along: Vec3, across: Vec3) -> Quat {
    let a = along.normalize();
    let n = a.cross(across).normalize();
    Quat::from_mat3(&Mat3::from_cols(a, n, a.cross(n)))
}

impl Build {
    /// From the places of the bones of a person who stands at rest.
    pub fn new(library: &Library, rest: &HashMap<String, Vec3>) -> Result<Self, Failure> {
        for name in library.rest.keys() {
            rest.get(name).ok_or_else(|| format!("the model has no bone {name}"))?;
        }
        let mut fit: HashMap<String, Quat> = library.bones.iter().map(|b| (b.clone(), Quat::IDENTITY)).collect();
        for e in ["_l", "_r"] {
            let way = |of: &HashMap<String, Vec3>, a: &str, b: &str| of[&format!("{b}{e}")] - of[&format!("{a}{e}")];
            for (a, b) in [("upperarm", "lowerarm"), ("lowerarm", "hand"), ("thigh", "calf"), ("calf", "foot")] {
                fit.insert(format!("{a}{e}"), shortest(way(rest, a, b), way(&library.rest, a, b)));
            }
            let palm = |of: &HashMap<String, Vec3>| axes(way(of, "hand", "middle_01"), way(of, "pinky_01", "index_01"));
            fit.insert(format!("hand{e}"), palm(&library.rest) * palm(rest).inverse());
            let flat = |of: &HashMap<String, Vec3>| way(of, "foot", "ball") * Vec3::new(1.0, 0.0, 1.0);
            let foot = shortest(flat(rest), flat(&library.rest));
            fit.insert(format!("foot{e}"), foot);
            fit.insert(format!("ball{e}"), foot);
        }
        let leg = |of: &HashMap<String, Vec3>| of["thigh_l"].y - of["ball_l"].y;
        let after: Vec<Quat> = library.bones.iter().map(|b| fit[b]).collect();
        Ok(Self {
            offsets: library.bones.iter().zip(&library.parents).map(|(b, p)| rest[b] - rest[&library.bones[*p]]).collect(),
            ratio: leg(rest) / leg(&library.rest),
            sole: rest["ball_l"].y,
            before: (0..after.len()).map(|k| if k == 0 { Quat::IDENTITY } else { after[library.parents[k]].inverse() }).collect(),
            after,
        })
    }

    pub fn fit(&self, pose: &mut Pose) {
        for (k, t) in pose.turns.iter_mut().enumerate() {
            *t = self.before[k] * *t * self.after[k];
        }
        pose.hips *= self.ratio;
    }

    /// The same for a bone that belongs to a hand.
    pub fn finger(&self, hand: usize, turn: Quat) -> Quat {
        self.after[hand].inverse() * turn * self.after[hand]
    }
}
