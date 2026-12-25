//! Where rocks, stumps, fallen trunks and mushrooms are: a pure function of the place, so that nothing
//! is stored. Every share is chosen by eye.
use std::collections::HashMap;
use std::f32::consts::TAU;
use std::sync::{Arc, RwLock};

use godot::builtin::{Vector2, Vector3};
use embrume_world::climate::Biome;
use embrume_world::floor::{LOGS, MUSHROOMS};
use embrume_world::grid::{draw, fbm};

use crate::world::Land;

/// Side of the plots worked out at once, in meters.
const PLOT: f32 = 36.0;
/// Side of the cells that hold one trunk or stump at most, one rock at most and one group of
/// mushrooms at most.
const WOOD: f32 = 9.0;
const ROCK: f32 = 4.5;
const FUNGI: f32 = 3.0;
/// Height that a walker steps up without jumping.
const STEP: f32 = 0.45;

/// A model of a thing, as far as its place and its shape go.
#[derive(Debug, Clone, Copy)]
pub struct Form {
    pub height: f32,
    pub radius: f32,
    /// Half its length, along its x axis for a trunk.
    pub half: f32,
}

/// One thing where it lies.
#[derive(Debug, Clone, Copy)]
pub struct Lying {
    /// Index of the kind in `THINGS`, and of the model among those of the kind.
    pub kind: usize,
    pub which: usize,
    pub at: Vector3,
    pub yaw: f32,
    pub scale: f32,
    /// Its upward direction and, for a trunk, the direction it lies in.
    pub up: Vector3,
    pub along: Vector3,
    pub form: Form,
}

impl Lying {
    pub const fn is_log(&self) -> bool {
        self.kind >= LOGS.start && self.kind < LOGS.end
    }

    /// Whether it stops a walker or carries one.
    const fn is_solid(&self) -> bool {
        self.kind < MUSHROOMS
    }

    /// Ends of the middle line of a trunk; twice the same place for the others.
    pub fn ends(&self) -> [Vector2; 2] {
        let reach = if self.is_log() { self.along * (self.form.half * self.scale) } else { Vector3::ZERO };
        [self.at - reach, self.at + reach].map(|p| Vector2::new(p.x, p.z))
    }

    /// Nearest point of the middle line, and the distance to it.
    fn nearest(&self, x: f32, z: f32) -> (Vector2, f32) {
        let [a, b] = self.ends();
        let (p, way) = (Vector2::new(x, z), b - a);
        let t = ((p - a).dot(way) / way.length_squared().max(1e-6)).clamp(0.0, 1.0);
        let near = a + way * t;
        (near, near.distance_to(p))
    }
}

pub struct Scenery {
    land: Arc<Land>,
    /// Models of each kind; empty when the plants were made without them.
    forms: Vec<Vec<Form>>,
    plots: RwLock<HashMap<[i32; 2], Arc<Vec<Lying>>>>,
}

fn is(biome: u8, of: &[Biome]) -> bool {
    of.iter().any(|b| biome == *b as u8)
}

fn smooth(low: f32, high: f32, v: f32) -> f32 {
    let t = ((v - low) / (high - low)).clamp(0.0, 1.0);
    t * t * (3.0 - 2.0 * t)
}

/// Share of the cells with a rock, by biome.
fn rocky(biome: u8) -> f32 {
    match Biome::ALL.get(usize::from(biome)) {
        Some(Biome::Rock) => 0.24,
        Some(Biome::Tundra) => 0.13,
        Some(Biome::Snow | Biome::Boreal | Biome::Mediterranean) => 0.09,
        Some(Biome::TemperateRainforest | Biome::TemperateForest | Biome::Steppe) => 0.06,
        Some(Biome::Beach) => 0.05,
        Some(Biome::Wetland) => 0.01,
        _ => 0.035,
    }
}

impl Scenery {
    pub fn new(land: Arc<Land>, forms: Vec<Vec<Form>>) -> Self {
        Self { land, forms, plots: RwLock::default() }
    }

    fn slope(&self, x: f32, z: f32) -> Vector3 {
        self.land.normal(x, z)
    }

    /// Feet of the trees that may stand on a plot.
    fn trees(&self, center: [f32; 2]) -> Vec<Vector2> {
        let Ok(trees) = self.land.trees.read() else { return Vec::new() };
        let reach = 0.5 * PLOT + 6.0;
        let near = |(x, z): &(f32, f32)| (x - center[0]).abs() < reach && (z - center[1]).abs() < reach;
        Land::tiles_near(center[0], center[1], reach)
            .flat_map(|tile| self.land.tile(tile).map(move |k| (tile, k)))
            .map(|(tile, k)| Land::place(tile, &trees[k]))
            .filter(near)
            .map(|(x, z)| Vector2::new(x, z))
            .collect()
    }

    /// Everything on the plots within `reach` of a place.
    pub fn near(&self, x: f32, z: f32, reach: f32) -> Vec<Arc<Vec<Lying>>> {
        let at = |v: f32| (v / PLOT).floor() as i32;
        let mut out = Vec::new();
        for j in at(z - reach)..=at(z + reach) {
            for i in at(x - reach)..=at(x + reach) {
                out.push(self.plot([i, j]));
            }
        }
        out
    }

    /// Works the plots out anew, after the ground was cleared.
    pub fn forget(&self) {
        if let Ok(mut plots) = self.plots.write() {
            plots.clear();
        }
    }

    fn plot(&self, key: [i32; 2]) -> Arc<Vec<Lying>> {
        if let Some(p) = self.plots.read().ok().and_then(|p| p.get(&key).cloned()) {
            return p;
        }
        let made = Arc::new(self.lay(key));
        if let Ok(mut plots) = self.plots.write() {
            // A long walk must not fill the memory.
            if plots.len() > 4000 {
                plots.clear();
            }
            plots.insert(key, made.clone());
        }
        made
    }

    fn lay(&self, [pi, pj]: [i32; 2]) -> Vec<Lying> {
        let mut out: Vec<Lying> = Vec::new();
        if self.forms.iter().all(Vec::is_empty) {
            return out;
        }
        let trees = self.trees([(pi as f32 + 0.5) * PLOT, (pj as f32 + 0.5) * PLOT]);
        let free = |l: &Lying, out: &[Lying]| {
            let wide = l.form.radius * l.scale;
            trees.iter().all(|t| l.nearest(t.x, t.y).1 > wide + 0.45)
                && out.iter().all(|o| {
                    let room = wide + o.form.radius * o.scale;
                    let [a, b] = l.ends();
                    [a, b, (a + b) * 0.5].iter().all(|p| o.nearest(p.x, p.y).1 > room)
                })
        };
        for (side, own) in [(WOOD, 930), (ROCK, 950), (FUNGI, 970)] {
            let n = (PLOT / side) as i32;
            for (i, j) in (0..n * n).map(|k| (pi * n + k % n, pj * n + k / n)) {
                let (x, z) = ((i as f32 + draw(i, j, own)) * side, (j as f32 + draw(i, j, own + 1)) * side);
                if self.land.is_bare(x, z) {
                    continue;
                }
                let y = self.land.height(x, z);
                let tries = if own == 930 { 6 } else { 1 };
                let mut found = (0..tries).filter_map(|k| match own {
                    930 => self.wood([i, j], [x, y, z], k),
                    950 => self.rock([i, j], [x, y, z]),
                    _ => self.mushrooms([i, j], [x, y, z]),
                });
                if let Some(l) = found.find(|l| free(l, &out)) {
                    out.push(l);
                }
            }
        }
        out
    }

    fn pick(&self, kind: usize, dice: f32) -> Option<(usize, Form)> {
        let forms = &self.forms[kind];
        let which = ((dice * forms.len() as f32) as usize).min(forms.len().checked_sub(1)?);
        Some((which, forms[which]))
    }

    fn rock(&self, [i, j]: [i32; 2], [x, y, z]: [f32; 3]) -> Option<Lying> {
        if y < -2.0 {
            return None;
        }
        let at = Land::cell(x, z);
        let (biome, wet) = (self.land.biome[at], f32::from(self.land.ground[at][3]) / 255.0);
        if self.land.canopy[at][3] == u8::MAX {
            return None;
        }
        let n = self.slope(x, z);
        // Rocks gather on slopes, along streams and in fields some tens of meters wide.
        let field = (0.35 + 2.4 * (fbm(x, z, 34.0, 2, 953) + 0.15).max(0.0)).min(2.4);
        let share = (rocky(biome) + 0.22 * smooth(0.93, 0.72, n.y) + 0.10 * smooth(0.72, 0.95, wet)) * field;
        if draw(i, j, 952) > share {
            return None;
        }
        let dice = draw(i, j, 954);
        let cold = is(biome, &[Biome::Tundra, Biome::Snow, Biome::Boreal]);
        let dry = is(biome, &[Biome::Mediterranean, Biome::Steppe, Biome::Savanna]);
        let kind = if (wet > 0.9 || y < 2.5) && dice < 0.5 {
            3
        } else if n.y < 0.82 || (dry && dice < 0.35) {
            1
        } else if dry || (cold && dice > 0.85) {
            2
        } else {
            usize::from(dice > 0.86)
        };
        // Small ones are the most common.
        let (which, form) = self.pick(kind, draw(i, j, 955).powf(1.8))?;
        let scale = 0.75 + 0.5 * draw(i, j, 956);
        let up = Vector3::UP.lerp(n, 0.7).normalized();
        // It leans less than the ground: sunk, its lower side does not hang in the air.
        let steep = (1.0 - n.y * n.y).max(0.0).sqrt() / n.y.max(0.2);
        let at = Vector3::new(x, y - (0.08 + 0.45 * steep) * form.half * scale, z);
        Some(Lying { kind, which, at, yaw: draw(i, j, 957) * TAU, scale, up, along: Vector3::ZERO, form })
    }

    fn wood(&self, [i, j]: [i32; 2], [x, y, z]: [f32; 3], attempt: u32) -> Option<Lying> {
        let at = Land::cell(x, z);
        let (biome, [_, moist, light, wet]) = (self.land.biome[at], self.land.ground[at].map(|v| f32::from(v) / 255.0));
        let forest = [
            Biome::Boreal,
            Biome::TemperateRainforest,
            Biome::TemperateForest,
            Biome::Mediterranean,
            Biome::TropicalDryForest,
            Biome::TropicalRainforest,
        ];
        // Dead wood lies under the trees it came from, more of it where it is moist.
        let share = 0.22 * smooth(0.75, 0.35, light) * (0.5 + 0.8 * moist);
        let n = self.slope(x, z);
        if y < 1.5 || wet > 0.99 || n.y < 0.78 || !is(biome, &forest) || draw(i, j, 932) > share {
            return None;
        }
        let dice = draw(i, j, 933);
        let conifer = dice < if is(biome, &[Biome::Boreal]) { 0.75 } else if is(biome, &[Biome::TemperateRainforest]) { 0.5 } else { 0.12 };
        let birch = !conifer && is(biome, &[Biome::Boreal, Biome::TemperateForest]) && dice > 0.75;
        let scale = 0.8 + 0.4 * draw(i, j, 936);
        if draw(i, j, 934) < 0.42 {
            let kind = if conifer { 5 } else { 4 };
            let (which, form) = self.pick(kind, draw(i, j, 935))?;
            let at = Vector3::new(x, y - 0.03, z);
            return Some(Lying { kind, which, at, yaw: draw(i, j, 937) * TAU, scale, up: Vector3::UP, along: Vector3::ZERO, form });
        }
        let kind = if conifer { 7 } else if birch { 8 } else { 6 };
        let (which, form) = self.pick(kind, draw(i, j, 935))?;
        let yaw = (draw(i, j, 937) + attempt as f32 * 0.381_966).fract() * TAU;
        let (way, half) = (Vector2::new(yaw.cos(), -yaw.sin()), form.half * scale);
        let under = |t: f32| self.land.height(x + way.x * t, z + way.y * t);
        // The trunk lies on its two ends; where the ground is far from that line, not there.
        let (low, high) = (under(-0.8 * half), under(0.8 * half));
        let middle = 0.5 * (low + high);
        let off = [-0.5_f32, 0.0, 0.5].map(|t| under(t * half) - (middle + (high - low) * t / 1.6));
        if off.iter().any(|o| o.abs() > 0.14) || (high - low).abs() > 0.5 * half {
            return None;
        }
        let along = Vector3::new(way.x * 1.6 * half, high - low, way.y * 1.6 * half).normalized();
        let up = Vector3::new(-along.x * along.y, 1.0 - along.y * along.y, -along.z * along.y).normalized();
        let at = Vector3::new(x, middle + off.iter().sum::<f32>() / 3.0 - 0.02, z);
        Some(Lying { kind, which, at, yaw, scale, up, along, form })
    }

    fn mushrooms(&self, [i, j]: [i32; 2], [x, y, z]: [f32; 3]) -> Option<Lying> {
        let at = Land::cell(x, z);
        let (biome, [_, moist, light, wet]) = (self.land.biome[at], self.land.ground[at].map(|v| f32::from(v) / 255.0));
        let n = self.slope(x, z);
        // They come in the moist shade, many together in some places and none in most.
        let place = smooth(0.02, 0.30, fbm(x, z, 21.0, 2, 973));
        let share = 0.30 * place * smooth(0.75, 0.40, light) * smooth(0.30, 0.55, moist);
        if y < 2.5 || wet > 0.95 || n.y < 0.75 || draw(i, j, 972) > share {
            return None;
        }
        let dice = draw(i, j, 974);
        let kind = match Biome::ALL.get(usize::from(biome))? {
            Biome::Boreal | Biome::TemperateForest => [0, 1, 1, 2, 3][(dice * 4.99) as usize],
            Biome::TemperateRainforest => [0, 1, 2, 3, 3][(dice * 4.99) as usize],
            Biome::Mediterranean => 0,
            Biome::TropicalDryForest | Biome::TropicalRainforest => 3,
            _ => return None,
        };
        let kind = MUSHROOMS + kind;
        let (which, form) = self.pick(kind, draw(i, j, 975))?;
        let at = Vector3::new(x, y - 0.005, z);
        let up = Vector3::UP.lerp(n, 0.8).normalized();
        Some(Lying { kind, which, at, yaw: draw(i, j, 977) * TAU, scale: 0.8 + 0.6 * draw(i, j, 976), up, along: Vector3::ZERO, form })
    }

    /// Height of the surface of a thing under a place, if the place is over it.
    fn surface(&self, l: &Lying, x: f32, z: f32, margin: f32) -> Option<f32> {
        let (near, away) = l.nearest(x, z);
        let wide = l.form.radius * l.scale + margin;
        if away >= wide {
            return None;
        }
        let base = if l.is_log() {
            // The line of the trunk, from its middle to the nearest point.
            let from = near - Vector2::new(l.at.x, l.at.z);
            let flat = Vector2::new(l.along.x, l.along.z);
            l.at.y + l.along.y * from.dot(flat) / flat.length_squared().max(1e-6)
        } else {
            l.at.y
        };
        let stump = (4..6).contains(&l.kind);
        let dome = if stump { 1.0 } else { (1.0 - (away / wide).powi(2)).sqrt() };
        Some(base + l.form.height * l.scale * dome)
    }

    /// Lets a walker at `at` step on low things and stops it at the others: its place
    /// afterwards, whose height is that of what is under its feet.
    pub fn stand(&self, at: Vector3) -> Vector3 {
        let mut place = at;
        let mut ground = self.land.height(at.x, at.z);
        for plot in self.near(at.x, at.z, 6.0) {
            for l in plot.iter().filter(|l| l.is_solid()) {
                let Some(top) = self.surface(l, place.x, place.z, 0.2) else { continue };
                let (near, away) = l.nearest(place.x, place.z);
                let low = l.form.height * l.scale <= STEP + 0.1;
                let flat = away < 0.7 * l.form.radius * l.scale;
                // Over it already, or a step up onto a low thing or onto the flat of a high one.
                if at.y >= top - 0.05 || ((low || flat) && top - at.y.max(ground) <= STEP) {
                    ground = ground.max(top);
                    continue;
                }
                let out = if away > 1e-3 { (Vector2::new(place.x, place.z) - near) / away } else { Vector2::new(1.0, 0.0) };
                let edge = near + out * (l.form.radius * l.scale + 0.2);
                (place.x, place.z) = (edge.x, edge.y);
                ground = self.land.height(place.x, place.z);
            }
        }
        place.y = ground;
        place
    }

    /// Kind of the thing that feet at `at` rest on, if any.
    pub fn under(&self, at: Vector3) -> Option<usize> {
        let ground = self.land.height(at.x, at.z);
        let plots = self.near(at.x, at.z, 6.0);
        let tops = plots.iter().flat_map(|p| p.iter()).filter(|l| l.is_solid()).filter_map(|l| Some((l.kind, self.surface(l, at.x, at.z, 0.2)?)));
        tops.filter(|(_, top)| *top > ground && (at.y - top).abs() < 0.1).max_by(|a, b| a.1.total_cmp(&b.1)).map(|(kind, _)| kind)
    }

    /// Whether a place is in a thing or within `margin` of one.
    pub fn holds(&self, at: Vector3, margin: f32) -> bool {
        let plots = self.near(at.x, at.z, 6.0);
        plots.iter().flat_map(|p| p.iter()).filter(|l| l.is_solid()).any(|l| self.surface(l, at.x, at.z, margin).is_some_and(|top| at.y < top + margin))
    }
}
