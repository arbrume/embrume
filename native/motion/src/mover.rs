//! One person who moves: walks as the captured people do, at the speed and on the ground of the
//! game, with feet that hold where they stand; and does other things meanwhile.
use std::sync::Arc;

use glam::{Quat, Vec2, Vec3};

use crate::library::{Build, Going, Library, Pose};
use crate::limbs::{bend, bend_towards, shortest};
use crate::matching::{AHEAD, Index, Way};
use crate::spring::{Fading, Following, exp, log, share, smooth};

/// Seconds between two searches when the way to go stays the same.
const LOOK: f32 = 0.15;
/// Seconds after which half the difference between two joined movements is gone.
pub const JOIN: f32 = 0.07;
/// The same for a deed that cuts short another one.
const CUT: f32 = 0.09;
/// Seconds in which the body leaves a stance that it held.
const BACK: f32 = 0.45;
/// How much faster or slower than captured a movement may be played, and its strides be.
const HASTE: [f32; 2] = [0.8, 1.3];
const STRIDE: [f32; 2] = [0.35, 1.6];
/// Distance from its captured place at which a resting foot steps after the body, in meters:
/// while standing and while walking.
const STRAY: [f32; 2] = [0.13, 0.32];
/// Turning at which a resting foot steps after the body, in radians.
const TWIST: f32 = 0.7;
/// Such a step: its seconds and its height.
const STEP: f32 = 0.26;
const RISE: f32 = 0.07;
/// How fast legs bring one velocity to another: a share of the difference (1/s), and at most
/// so many meters per second in a second, which is what makes a runner take a bend.
const GRIP: f32 = 11.0;
const PULL: f32 = 24.0;
/// Seconds in which a bearing is taken on or given up.
const BEAR: f32 = 0.35;
/// Who goes on as before keeps to one stride that goes round, while the velocity is this near to
/// the wanted one, as a share, and both headings to the way, in radians.
const EVEN: f32 = 0.15;
const AHEAD_ON: f32 = 0.45;
/// How much better the pace of another such stride must fit, as a share.
const FITTER: f32 = 0.06;

/// What the game asks of the person in a frame. The space is that of the ground: the world, or
/// the deck of a boat. Headings are turns about Y from Z.
#[derive(Debug, Clone, Copy, Default)]
pub struct Wish {
    pub at: Vec3,
    pub heading: f32,
    pub velocity: Vec3,
    /// The velocity and the heading that the person is coming to.
    pub wanted: Vec3,
    pub facing: f32,
    pub airborne: bool,
    /// Depth of the water, 0 dry to 1 at the hips.
    pub wade: f32,
    /// Where the eyes go, from the heading: turn and height.
    pub gaze: Vec2,
}

/// Height and direction of the ground at a place.
pub type Ground<'a> = &'a dyn Fn(Vec3) -> (f32, Vec3);

#[derive(Debug, Clone, Default)]
struct Foot {
    /// The ball of the foot in space, without the lift of a step.
    at: Vec3,
    /// Where it rests.
    held: Option<Vec3>,
    stray: Fading,
    /// Heading when it came to rest, and how much of it is still kept.
    heading: f32,
    twist: f32,
    /// Share of a step after the body that is done, from where.
    step: Option<(f32, Vec3, f32)>,
    /// The ground under it.
    ground: f32,
    up: Vec3,
    seen: Vec3,
    /// Seconds it still rests although the captured foot is leaving.
    late: f32,
}

/// Something done once, on top of getting about.
#[derive(Debug, Clone, Copy)]
struct Deed {
    clip: usize,
    at: f32,
    end: f32,
    haste: f32,
    fade: f32,
    /// Whether the legs take part while the person stands.
    whole: bool,
    /// Goes on until told otherwise, in its last posture unless it goes round.
    keeps: bool,
}

/// How the upper body is carried for a while, whatever the legs do: arms close in the cold.
#[derive(Debug, Clone, Copy, Default)]
struct Bearing {
    clip: Option<usize>,
    at: f32,
    /// How much of it shows, and how much of that in the right arm.
    share: f32,
    right: f32,
}

/// A hand that holds on to something: place, turn and how much it counts.
#[derive(Debug, Clone, Copy, Default)]
pub struct Hold {
    pub at: Vec3,
    pub turn: Option<Quat>,
    pub share: f32,
}

/// A tool with a handle, led along a path of its own; the hands follow it.
#[derive(Debug, Clone, Copy, Default)]
pub struct Wield {
    /// Where the right hand closes around the handle, seen from the chest: +X to the left, +Z ahead.
    pub at: Vec3,
    /// The way of the handle, towards the head of the tool.
    pub along: Vec3,
    /// How much it counts for the right arm, and for the left one, whose place is `apart` further
    /// along the handle.
    pub share: [f32; 2],
    pub apart: f32,
}

/// How a handle lies in a hand: its turn seen from the hand, along Y towards the thumb and with the
/// fingers along -Z, and the middle of what the hand closes around.
#[derive(Debug, Clone, Copy, Default)]
pub struct Grasp {
    pub turn: Quat,
    pub at: Vec3,
}

/// How much of the turning of the chest a led tool takes part in.
const SWAY: f32 = 0.5;

pub struct Mover {
    library: Arc<Library>,
    index: Arc<Index>,
    build: Build,
    clip: usize,
    at: f32,
    /// Mean speed ahead of each clip that goes round, 0 for the others.
    paces: Vec<f32>,
    /// A movement asked for by name instead of getting about.
    mode: Option<usize>,
    looked: f32,
    asked: (Vec3, f32),
    haste: f32,
    stride: f32,
    bent: f32,
    fades: Vec<Fading>,
    sway: Fading,
    shown: Pose,
    before: Pose,
    lasted: f32,
    deed: Option<Deed>,
    weight: f32,
    legs: f32,
    /// The posture of the deed, and what is left of the one it cut short.
    done: Pose,
    rests: Vec<Fading>,
    drop: Fading,
    bearing: Bearing,
    borne: Bearing,
    /// Leaning of the whole body, sideways and ahead, in radians: into a wind, under a load.
    pub bow: Vec2,
    /// Speed at which the deed carries the person along, sideways and ahead.
    carried: Vec2,
    feet: [Foot; 2],
    height: Following,
    dip: f32,
    /// Meters up for each meter ahead.
    steep: f32,
    lean: Vec2,
    past: Vec3,
    gaze: Vec2,
    fresh: bool,
    was_airborne: bool,
    pub holds: [Hold; 2],
    pub wield: Wield,
    pub grasps: [Grasp; 2],
    /// For the feet of who sits in a narrow hull: how far apart, as a share, and how high at least.
    pub narrow: (f32, f32),
    /// Feet that came down in this frame, the left first.
    pub steps: [bool; 2],
    /// The result: turns of the bones to their parents, and the pelvis from the root.
    pub turns: Vec<Quat>,
    pub hips: Vec3,
    spaces: Vec<Quat>,
    places: Vec<Vec3>,
}

fn flat(v: Vec3) -> Vec2 {
    Vec2::new(v.x, v.z)
}

fn wrap(a: f32) -> f32 {
    a - std::f32::consts::TAU * (a / std::f32::consts::TAU).round()
}

/// Turns a direction (sideways, ahead) by a heading.
fn turned(v: Vec2, yaw: f32) -> Vec2 {
    let (s, c) = yaw.sin_cos();
    Vec2::new(v.x * c + v.y * s, v.y * c - v.x * s)
}

impl Mover {
    pub fn new(library: Arc<Library>, index: Arc<Index>, build: Build) -> Self {
        let n = library.bones.len();
        let clip = library.clips.iter().position(|c| c.kind == "stand").unwrap_or(0);
        let mut shown = Pose::default();
        library.sample(clip, 0.0, &mut shown);
        build.fit(&mut shown);
        Self {
            paces: (0..library.clips.len()).map(|c| library.steady(c)).collect(),
            index,
            build,
            clip,
            at: 0.0,
            mode: None,
            looked: 0.0,
            asked: (Vec3::ZERO, 0.0),
            haste: 1.0,
            stride: 1.0,
            bent: 0.0,
            fades: vec![Fading::default(); n],
            sway: Fading::default(),
            before: shown.clone(),
            turns: shown.turns.clone(),
            hips: shown.hips,
            shown,
            lasted: 1.0 / 60.0,
            deed: None,
            weight: 0.0,
            legs: 1.0,
            done: Pose::default(),
            rests: vec![Fading::default(); n],
            drop: Fading::default(),
            bearing: Bearing::default(),
            borne: Bearing::default(),
            bow: Vec2::ZERO,
            carried: Vec2::ZERO,
            feet: Default::default(),
            height: Following::default(),
            dip: 0.0,
            steep: 0.0,
            lean: Vec2::ZERO,
            past: Vec3::ZERO,
            gaze: Vec2::ZERO,
            fresh: true,
            was_airborne: false,
            holds: Default::default(),
            wield: Wield::default(),
            grasps: Default::default(),
            narrow: (1.0, 0.0),
            steps: [false; 2],
            spaces: vec![Quat::IDENTITY; n],
            places: vec![Vec3::ZERO; n],
            library,
        }
    }

    /// Forgets where the feet were: the person is put somewhere else.
    pub fn place(&mut self) {
        self.fresh = true;
    }

    /// Plays a movement from a second of it on, over and over if it goes round; gets about for none.
    pub fn turn_to(&mut self, clip: Option<usize>, from: f32) {
        if clip == self.mode {
            return;
        }
        self.mode = clip;
        if let Some(c) = clip {
            self.join(c, from);
        } else {
            self.looked = LOOK;
        }
    }

    pub fn act(&mut self, clip: usize, span: [f32; 2], haste: f32, whole: bool, keeps: bool) {
        let end = span[1].min(self.library.seconds(clip));
        let long = (end - span[0]).max(0.05) / haste;
        self.deed = Some(Deed { clip, at: span[0], end, haste, fade: (long * 0.3).min(0.16), whole, keeps });
        // A deed that cuts short another one starts from where the body is.
        let cuts = self.weight > 0.05 && self.done.turns.len() == self.rests.len();
        let mut to = Pose::default();
        self.library.sample(clip, span[0], &mut to);
        self.build.fit(&mut to);
        for (k, f) in self.rests.iter_mut().enumerate() {
            *f = Fading { at: if cuts { log(self.done.turns[k] * to.turns[k].inverse()) } else { Vec3::ZERO }, speed: Vec3::ZERO };
        }
        self.drop = Fading { at: if cuts { self.done.hips - to.hips } else { Vec3::ZERO }, speed: Vec3::ZERO };
    }

    /// Carries the upper body as in a movement that goes round, as much as `share`, the right arm
    /// as much as `right` of that; none to let it be.
    pub fn bear(&mut self, clip: Option<usize>, share: f32, right: f32) {
        self.bearing = Bearing { clip, at: 0.0, share: if clip.is_some() { share } else { 0.0 }, right };
    }

    /// Lays the bearing over the posture of getting about.
    fn carry(&mut self, pose: &mut Pose, dt: f32) {
        let same = self.borne.clip == self.bearing.clip;
        let goal = if same { self.bearing.share } else { 0.0 };
        let step = dt / BEAR;
        self.borne.share += (goal - self.borne.share).clamp(-step, step);
        self.borne.right += (self.bearing.right - self.borne.right).clamp(-step, step);
        if !same && self.borne.share <= 0.0 {
            self.borne = Bearing { share: 0.0, ..self.bearing };
        }
        let Some(clip) = self.borne.clip.filter(|_| self.borne.share > 0.0) else { return };
        self.borne.at = (self.borne.at + dt) % self.library.seconds(clip);
        let mut posture = Pose::default();
        self.library.sample(clip, self.borne.at, &mut posture);
        self.build.fit(&mut posture);
        let p = &self.library.parts;
        posture.turns[p.spine[0]] = pose.turns[p.pelvis].inverse() * posture.turns[p.pelvis] * posture.turns[p.spine[0]];
        let share = smooth(self.borne.share);
        let shoulder = self.library.parents[p.arms[1][0]];
        for k in 0..pose.turns.len() {
            if k == p.pelvis || p.legs.iter().any(|l| l.contains(&k)) {
                continue;
            }
            let right = k == shoulder || p.arms[1].contains(&k);
            pose.turns[k] = pose.turns[k].slerp(posture.turns[k], if right { share * self.borne.right } else { share });
        }
    }

    /// Ends what is being done.
    pub fn rest(&mut self) {
        if let Some(d) = &mut self.deed {
            // Out of a wide stance the body comes back while the feet step under it.
            if d.keeps && d.whole {
                d.fade = d.fade.max(BACK);
            }
            d.keeps = false;
            d.end = d.end.min(d.at + d.fade * d.haste);
        }
    }

    /// Seconds of the deed that are left.
    pub fn left(&self) -> f32 {
        self.deed.map_or(0.0, |d| if d.keeps { f32::MAX } else { (d.end - d.at) / d.haste })
    }

    /// Goes on with another moment, the difference fading out.
    fn join(&mut self, clip: usize, at: f32) {
        let (mut to, mut next) = (Pose::default(), Pose::default());
        let step = 1.0 / self.library.rate;
        self.library.sample(clip, at, &mut to);
        self.library.sample(clip, at + step, &mut next);
        self.build.fit(&mut to);
        self.build.fit(&mut next);
        for (k, f) in self.fades.iter_mut().enumerate() {
            f.at = log(self.shown.turns[k] * to.turns[k].inverse());
            let speed = log(self.shown.turns[k] * self.before.turns[k].inverse()) / self.lasted;
            f.speed = (speed - log(next.turns[k] * to.turns[k].inverse()) / step).clamp_length_max(12.0);
        }
        self.sway.at = self.shown.hips - to.hips;
        self.sway.speed = ((self.shown.hips - self.before.hips) / self.lasted - (next.hips - to.hips) / step).clamp_length_max(2.0);
        self.clip = clip;
        self.at = at;
    }

    /// The way over the ground in the seconds to come.
    fn onward(&self, wish: &Wish, seconds: f32) -> Vec2 {
        let step = 1.0 / 40.0;
        let (mut at, mut speed) = (Vec2::ZERO, flat(wish.velocity));
        for _ in 0..(seconds / step).round() as usize {
            speed += ((flat(wish.wanted) - speed) * GRIP).clamp_length_max(PULL) * step;
            at += speed * step;
        }
        at
    }

    /// The stride that goes round and suits a steady way straight ahead, if this is one.
    fn stride(&self, wish: &Wish) -> Option<usize> {
        let (now, to) = (flat(wish.velocity), flat(wish.wanted));
        let pace = to.length();
        if pace < 0.4 || now.distance(to) > EVEN * pace {
            return None;
        }
        let way = to.x.atan2(to.y);
        if wrap(way - wish.heading).abs().max(wrap(way - wish.facing).abs()) > AHEAD_ON {
            return None;
        }
        let misfit = |c: usize| (self.paces[c] * self.build.ratio / pace).ln().abs();
        let best = (0..self.paces.len()).filter(|c| self.paces[*c] > 0.0).min_by(|a, b| misfit(*a).total_cmp(&misfit(*b)))?;
        let keeps = self.paces[self.clip] > 0.0 && misfit(self.clip) < misfit(best) + FITTER;
        Some(if keeps { self.clip } else { best })
    }

    /// Finds the captured moment to go on with.
    fn choose(&mut self, wish: &Wish, dt: f32) {
        self.looked += dt;
        let still = wish.wanted.length() < 0.05 && flat(wish.velocity).length() < 0.3;
        let stands = self.library.clips[self.clip].kind == "stand";
        if still {
            if !stands && let Some(c) = self.library.clips.iter().position(|c| c.kind == "stand") {
                self.join(c, (self.at * 0.37) % (self.library.seconds(c) * 0.6));
            } else if stands && self.at > self.library.seconds(self.clip) - 0.3 {
                self.join(self.clip, 0.2);
            }
            return;
        }
        let other = self.asked.0.distance(wish.wanted) > 0.6 || wrap(self.asked.1 - wish.facing).abs() > 0.5;
        let frame = self.library.frame(self.clip, self.at);
        let here = self.index.of(frame).filter(|_| self.library.clips[self.clip].kind != "deed");
        if here.is_some() && self.looked < if other { 0.05 } else { LOOK } {
            return;
        }
        let round = self.stride(wish);
        if round == Some(self.clip) {
            return;
        }
        self.looked = 0.0;
        self.asked = (wish.wanted, wish.facing);
        let mut way = Way::default();
        for (j, t) in AHEAD.iter().enumerate() {
            let ends = 1.0 - (-7.0 * t).exp();
            way.at[j] = turned(self.onward(wish, *t), -wish.heading) / self.build.ratio;
            let yaw = wrap(wish.facing - wish.heading) * ends;
            way.heading[j] = Vec2::new(yaw.sin(), yaw.cos());
        }
        let start = here.or_else(|| self.library.clips.iter().find(|c| c.kind == "stand").and_then(|c| self.index.of(c.first)));
        let question = self.index.question(start.unwrap_or(0), &way);
        let now = here.filter(|_| round.is_none()).map_or(f32::MAX, |m| self.index.cost(m, &question));
        if let Some((m, _)) = self.index.search(&question, now * 0.92, round) {
            let (frame, clip) = (self.index.frames[m].0 as usize, self.index.frames[m].1 as usize);
            let at = (frame - self.library.clips[clip].first) as f32 / self.library.rate;
            if clip != self.clip || (at - self.at).abs() > 0.2 {
                self.join(clip, at);
            }
        }
    }

    /// How the captured pace becomes that of the person: faster steps and longer strides.
    fn suit(&mut self, pace: Vec2, wish: &Wish, dt: f32) {
        let real = turned(flat(wish.velocity), -wish.heading);
        let (mut haste, mut stride, mut bent) = (1.0, 1.0, 0.0);
        if pace.length() > 0.2 {
            let more = real.length() / pace.length();
            // On steep ground the steps are short and quick.
            let short = 1.0 + 0.7 * self.steep.abs().min(1.2);
            haste = (more.sqrt() * short).clamp(HASTE[0], HASTE[1] * short);
            stride = (more / haste).clamp(STRIDE[0], STRIDE[1]);
            if real.length() > 0.4 {
                bent = wrap(real.x.atan2(real.y) - pace.x.atan2(pace.y));
                bent = if bent.abs() < 1.2 { bent } else { 0.0 };
            }
        }
        let s = share(0.05, dt);
        self.haste += (haste - self.haste) * s;
        self.stride += (stride - self.stride) * s;
        self.bent += (bent - self.bent) * s;
    }

    /// Lays the deed over the posture. Returns the feet that rest in it, if the legs take part.
    fn overlay(&mut self, pose: &mut Pose, moving: bool, dt: f32) -> Option<[bool; 2]> {
        let Some(mut d) = self.deed else {
            self.weight = 0.0;
            self.carried = Vec2::ZERO;
            return None;
        };
        d.at += dt * d.haste;
        let clip = &self.library.clips[d.clip];
        if d.keeps && d.at >= d.end {
            d.at = if clip.round { d.at - d.end } else { d.end };
        }
        let travels = clip.travels;
        let left = if d.keeps { f32::MAX } else { (d.end - d.at) / d.haste };
        self.deed = (left > 0.0).then_some(d);
        self.weight = (self.weight + dt / d.fade).min(1.0).min((left / d.fade).max(0.0));
        let w = smooth(self.weight);
        let legs = f32::from(u8::from(d.whole && (travels || !moving)));
        self.legs += (legs - self.legs) * share(0.07, dt);
        let mut done = Pose::default();
        let going = self.library.sample(d.clip, d.at, &mut done);
        self.build.fit(&mut done);
        for (k, f) in self.rests.iter_mut().enumerate() {
            f.advance(CUT, dt);
            done.turns[k] = exp(f.at) * done.turns[k];
        }
        self.drop.advance(CUT, dt);
        done.hips += self.drop.at;
        self.done = done.clone();
        // A smaller person makes up in the air for what the steps are shorter.
        let ratio = self.build.ratio;
        let far = if clip.flight > 0.0 && going.feet == [false; 2] { ratio + (1.0 - ratio) * clip.flight } else { ratio };
        self.carried = if travels && d.at < d.end { Vec2::new(going.pace.x, going.pace.y) * far * d.haste } else { Vec2::ZERO };
        let p = &self.library.parts;
        let low = |k: usize| k == p.pelvis || p.legs.iter().any(|l| l.contains(&k));
        let pelvis = pose.turns[p.pelvis].slerp(done.turns[p.pelvis], w * self.legs);
        // The trunk keeps its own bearing over hips that go on walking.
        done.turns[p.spine[0]] = pelvis.inverse() * done.turns[p.pelvis] * done.turns[p.spine[0]];
        for k in 0..pose.turns.len() {
            pose.turns[k] = pose.turns[k].slerp(done.turns[k], if low(k) { w * self.legs } else { w });
        }
        pose.hips = pose.hips.lerp(done.hips, w * self.legs);
        (w * self.legs > 0.5).then_some(going.feet)
    }

    fn unfold(&mut self) {
        self.spaces[0] = self.turns[0];
        self.places[0] = self.hips;
        for k in 1..self.turns.len() {
            let p = self.library.parents[k];
            self.spaces[k] = self.spaces[p] * self.turns[k];
            self.places[k] = self.places[p] + self.spaces[p] * self.build.offsets[k];
        }
    }

    pub fn advance(&mut self, wish: &Wish, ground: Ground, dt: f32) {
        let dt = dt.clamp(1e-4, 0.1);
        if self.fresh || wish.at.distance(self.past) > 1.0 + wish.velocity.length() * dt * 3.0 {
            self.settle(wish, ground);
        }
        let ahead = flat(wish.velocity).length();
        let rise = if wish.airborne || ahead < 0.3 { 0.0 } else { ((wish.at.y - self.past.y) / (ahead * dt)).clamp(-1.4, 1.4) };
        self.steep += (rise - self.steep) * share(0.05, dt);
        self.past = wish.at;
        let about = self.mode.is_none();
        if about {
            self.choose(wish, dt);
        }
        let mut pose = Pose::default();
        self.at += dt * if about { self.haste } else { 1.0 };
        let mut going = self.library.sample(self.clip, self.at, &mut pose);
        self.build.fit(&mut pose);
        self.suit(Vec2::new(going.pace.x, going.pace.y) * self.build.ratio, wish, dt);
        for (k, f) in self.fades.iter_mut().enumerate() {
            f.advance(JOIN, dt);
            pose.turns[k] = exp(f.at) * pose.turns[k];
        }
        self.sway.advance(JOIN, dt);
        pose.hips += self.sway.at;
        std::mem::swap(&mut self.before, &mut self.shown);
        self.shown = pose.clone();
        self.lasted = dt;
        let speed = flat(wish.velocity).length();
        self.carry(&mut pose, dt);
        let feet = self.overlay(&mut pose, speed > 0.3 || !about, dt);
        going.feet = feet.unwrap_or(going.feet);
        self.incline(&mut pose, wish, about, dt);
        self.turns = pose.turns;
        self.hips = pose.hips;
        self.unfold();
        self.stand(wish, &going, ground, about && !wish.airborne, dt);
        self.look(wish, about, dt);
        self.reach();
    }

    /// Puts the feet under a person who comes from elsewhere.
    fn settle(&mut self, wish: &Wish, ground: Ground) {
        self.fresh = false;
        let shown = Pose { turns: self.shown.turns.clone(), hips: self.shown.hips };
        (self.turns, self.hips) = (shown.turns, shown.hips);
        self.unfold();
        self.height = Following { at: wish.at.y, speed: 0.0 };
        for s in 0..2 {
            let at = wish.at + Quat::from_rotation_y(wish.heading) * (self.places[self.library.parts.legs[s][3]] * Vec3::new(1.0, 0.0, 1.0));
            let (y, up) = ground(at);
            self.feet[s] = Foot { at, seen: at, ground: if wish.airborne { wish.at.y } else { y }, up, heading: wish.heading, ..Default::default() };
        }
    }

    /// Leans into a change of speed, a bend and a slope.
    fn incline(&mut self, pose: &mut Pose, wish: &Wish, about: bool, dt: f32) {
        let pull = turned(flat(wish.wanted - wish.velocity), -wish.heading) * 0.03;
        let climb = turned(flat(wish.velocity).normalize_or_zero(), -wish.heading) * self.steep * 0.2;
        let goal = if about && !wish.airborne { (pull + climb).clamp_length_max(0.14) } else { Vec2::ZERO };
        self.lean += (goal + self.bow - self.lean) * share(0.09, dt);
        pose.turns[0] = Quat::from_scaled_axis(Vec3::new(self.lean.y, 0.0, -self.lean.x)) * pose.turns[0];
    }

    /// Plants the feet, sets the height of the pelvis, and bends the legs in between.
    fn stand(&mut self, wish: &Wish, going: &Going, ground: Ground, firm: bool, dt: f32) {
        let legs = self.library.parts.legs;
        let space = Quat::from_rotation_y(wish.heading);
        let speed = flat(wish.velocity).length();
        let along = turned(Vec2::new(going.pace.x, going.pace.y).normalize_or_zero(), 0.0);
        let bent = turned(along, self.bent);
        let mut goals = [(Vec3::ZERO, Quat::IDENTITY); 2];
        self.steps = [false; 2];
        for s in 0..2 {
            let [_, _, ankle, ball] = legs[s];
            let mut want = self.places[ball];
            let mut lift = (want.y - self.build.sole).max(-0.004) * (1.0 + wish.wade);
            if !firm {
                want.x *= self.narrow.0;
                lift = lift.max(self.narrow.1);
            }
            if firm {
                let part = flat(want).dot(along);
                let to = flat(want) + (bent * self.stride - along) * part;
                want = Vec3::new(to.x, 0.0, to.y);
            }
            want = wish.at + space * (want * Vec3::new(1.0, 0.0, 1.0));
            want.y = 0.0;
            let other = &self.feet[1 - s];
            let (busy, alone) = (other.step.is_some(), other.step.is_none() && other.held.is_none());
            let f = &mut self.feet[s];
            // A walker keeps one foot down until the other one bears.
            f.late = if going.feet[s] { 0.0 } else { f.late + dt };
            let rests = going.feet[s] || f.held.is_some() && alone && f.late < 0.1 && lift < 0.06 && speed < 3.0;
            f.stray.advance(0.07, dt);
            f.twist *= 1.0 - share(0.07, dt);
            let mut rise = 0.0;
            let mut at = want + f.stray.at;
            if let Some((mut done, from, yaw)) = f.step.filter(|_| firm) {
                done += dt / STEP;
                at = from.lerp(want, smooth(done));
                f.twist = wrap(yaw - wish.heading) * (1.0 - smooth(done));
                rise = RISE * (done.min(1.0) * std::f32::consts::PI).sin();
                f.step = (done < 1.0).then_some((done, from, yaw));
                f.stray = Fading::default();
                if done >= 1.0 {
                    self.steps[s] = true;
                }
            } else if firm && rests {
                let held = *f.held.get_or_insert_with(|| {
                    f.heading = wish.heading + f.twist;
                    self.steps[s] = speed > 0.3;
                    at
                });
                at = held;
                f.twist = wrap(f.heading - wish.heading);
                let far = STRAY[usize::from(speed > 0.3)];
                if !busy && (held.distance(want) > far || f.twist.abs() > TWIST) || held.distance(want) > far * 2.0 {
                    f.step = Some((0.0, held, f.heading));
                    f.held = None;
                }
            } else if let Some(held) = f.held.take() {
                f.stray = Fading { at: held - want, speed: Vec3::ZERO };
                at = held;
            }
            if !firm {
                f.step = None;
            }
            let pace = (at - f.seen) / dt;
            f.seen = at;
            // The ground there, and a little ahead of a foot in the air, so that it clears a step.
            let (mut y, up) = if firm { ground(at.with_y(wish.at.y)) } else { (wish.at.y, Vec3::Y) };
            if firm && f.held.is_none() {
                let ahead = ground((at + pace.clamp_length_max(6.0) * 0.08).with_y(wish.at.y)).0;
                y = y.max(ahead.min(y + 0.3));
            }
            let most = if firm { (3.0 + pace.length().min(12.0)) * dt } else { 8.0 * dt };
            // Quicker up than down: a foot that comes down on the edge of a step gets onto it at once.
            f.ground += (y - f.ground).clamp(-most, most.max(9.0 * dt));
            f.up = f.up.lerp(up, share(0.04, dt)).normalize_or(Vec3::Y);
            f.at = at.with_y(f.ground);
            let tilt = shortest(Vec3::Y, Vec3::Y.lerp(f.up, 1.0 - smooth((lift + rise) / 0.18)));
            let turn = space.inverse() * tilt * Quat::from_rotation_y(wish.heading + f.twist) * self.spaces[ankle];
            let mut place = space.inverse() * (f.at - wish.at);
            place.y = f.ground + self.build.sole + lift + rise;
            goals[s] = (place - turn * self.build.offsets[ball], turn);
        }
        self.raise(wish, firm, dt, &goals);
        for s in 0..2 {
            let [thigh, calf, ankle, _] = legs[s];
            let (goal, turn) = goals[s];
            let goal = goal - Vec3::Y * wish.at.y;
            let side = self.spaces[calf] * Vec3::Z;
            let (upper, lower) = bend(self.places[thigh], self.places[calf], self.places[ankle], goal, side);
            self.spaces[thigh] = upper * self.spaces[thigh];
            self.spaces[calf] = lower * self.spaces[calf];
            self.spaces[ankle] = turn;
            self.turns[thigh] = self.spaces[0].inverse() * self.spaces[thigh];
            self.turns[calf] = self.spaces[thigh].inverse() * self.spaces[calf];
            self.turns[ankle] = self.spaces[calf].inverse() * turn;
        }
        self.was_airborne = wish.airborne;
    }

    /// The pelvis follows the ground under both feet, as far as the legs reach.
    fn raise(&mut self, wish: &Wish, firm: bool, dt: f32, goals: &[(Vec3, Quat); 2]) {
        let legs = self.library.parts.legs;
        if firm {
            if self.was_airborne {
                self.height.speed = self.height.speed.min(0.0);
            }
            let middle = (self.feet[0].ground + self.feet[1].ground) * 0.5;
            let climb = self.steep * flat(wish.velocity).length();
            self.height.advance(middle.clamp(wish.at.y - 0.5, wish.at.y + 0.5), climb, 0.055, dt);
        } else {
            self.height = Following { at: wish.at.y, speed: wish.velocity.y };
        }
        let mut over = 0.0_f32;
        for s in 0..2 {
            let [thigh, calf, ankle, _] = legs[s];
            let long = (self.build.offsets[calf].length() + self.build.offsets[ankle].length()) * 0.996;
            let hip = self.places[thigh] + Vec3::Y * self.height.at;
            let wide = flat(hip - goals[s].0).length().min(long * 0.8);
            if firm {
                over = over.max(hip.y - goals[s].0.y - (long * long - wide * wide).sqrt());
            }
        }
        self.dip += (over.min(0.45) - self.dip) * share(if over > self.dip { 0.02 } else { 0.08 }, dt);
        let lift = Vec3::Y * (self.height.at - wish.at.y - self.dip);
        self.hips += lift;
        for p in &mut self.places {
            *p += lift;
        }
    }

    /// Turns neck and head some of the way to where the eyes go.
    fn look(&mut self, wish: &Wish, about: bool, dt: f32) {
        let free = 1.0 - self.weight;
        let goal = if about && wish.gaze.x.abs() < 2.4 { Vec2::new(wish.gaze.x.clamp(-1.0, 1.0), wish.gaze.y.clamp(-0.6, 0.5)) * 0.7 * free } else { Vec2::ZERO };
        self.gaze += (goal - self.gaze) * share(0.12, dt);
        let half = Quat::from_rotation_y(self.gaze.x * 0.5) * Quat::from_rotation_x(-self.gaze.y * 0.5);
        for k in [self.library.parts.neck, self.library.parts.head] {
            let above = self.spaces[self.library.parents[k]];
            self.turns[k] = above.inverse() * half * above * self.turns[k];
        }
        self.unfold();
    }

    /// Brings the hands to the handle of the tool that is led.
    fn lead(&mut self) {
        let w = self.wield;
        if w.share[0] <= 0.0 {
            return;
        }
        let chest = self.library.parts.spine[2];
        // With the chest it turns, but it does not bow with it.
        let ahead = self.spaces[chest] * Vec3::Z;
        let frame = Quat::from_rotation_y(ahead.x.atan2(ahead.z) * SWAY);
        let along = (frame * w.along).normalize_or(Vec3::Y);
        let right = self.places[chest] + frame * w.at;
        for (s, at) in [(1, right), (0, right + along * w.apart)] {
            let share = if s == 1 { w.share[0] } else { w.share[0] * w.share[1] };
            if share <= 0.0 {
                continue;
            }
            let [arm, fore, hand] = self.library.parts.arms[s];
            let grasp = self.grasps[s];
            let side = Vec3::new(if s == 0 { 0.5 } else { -0.5 }, -1.0, -0.5);
            let mut turn = self.spaces[hand];
            let mut limbs = (Quat::IDENTITY, Quat::IDENTITY);
            // The wrist bends as little as the handle allows, which moves the elbow a little.
            for _ in 0..3 {
                let elbow = self.places[arm] + limbs.0 * (self.places[fore] - self.places[arm]);
                let ahead = (at - elbow).normalize_or(Vec3::Z) + Vec3::NEG_Y * 0.15;
                let fingers = (ahead - along * ahead.dot(along)).normalize_or(along.any_orthonormal_vector());
                let tool = Quat::from_mat3(&glam::Mat3::from_cols(fingers.cross(along), along, -fingers));
                turn = (tool * grasp.turn.inverse()).normalize();
                limbs = bend_towards(self.places[arm], self.places[fore], self.places[hand], at - turn * grasp.at, side, 2.0);
            }
            let above = self.spaces[self.library.parents[arm]];
            let a = self.spaces[arm].slerp(limbs.0 * self.spaces[arm], share);
            let b = self.spaces[fore].slerp(limbs.1 * self.spaces[fore], share);
            let turn = self.spaces[hand].slerp(turn, share);
            self.turns[arm] = above.inverse() * a;
            self.turns[fore] = a.inverse() * b;
            self.turns[hand] = b.inverse() * turn;
        }
        self.unfold();
    }

    /// Brings the hands to what they hold.
    fn reach(&mut self) {
        self.lead();
        for s in 0..2 {
            let hold = self.holds[s];
            if hold.share <= 0.0 {
                continue;
            }
            let [arm, fore, hand] = self.library.parts.arms[s];
            let above = self.library.parents[arm];
            let goal = self.places[hand].lerp(hold.at, hold.share);
            let side = Vec3::new(if s == 0 { 0.4 } else { -0.4 }, -1.0, -0.6);
            let (upper, lower) = bend(self.places[arm], self.places[fore], self.places[hand], goal, side);
            let (a, b) = (upper * self.spaces[arm], lower * self.spaces[fore]);
            let turn = hold.turn.map_or(self.spaces[hand], |t| self.spaces[hand].slerp(t, hold.share));
            self.turns[arm] = self.spaces[above].inverse() * a;
            self.turns[fore] = a.inverse() * b;
            self.turns[hand] = b.inverse() * turn;
        }
        self.unfold();
    }

    /// Velocity at which the deed carries the person along, sideways and ahead.
    pub fn carried(&self) -> Vec2 {
        self.carried
    }

    /// Place of the ball of a foot in space, whether it is held, and the ground under it.
    pub fn foot(&self, side: usize) -> (Vec3, bool, f32) {
        let f = &self.feet[side];
        (f.at, f.held.is_some(), f.ground)
    }

    pub fn doing(&self) -> (&str, f32) {
        (&self.library.clips[self.clip].name, self.at)
    }

    pub fn finger(&self, side: usize, turn: Quat) -> Quat {
        self.build.finger(self.library.parts.arms[side][2], turn)
    }
}
