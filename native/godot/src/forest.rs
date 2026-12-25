//! Draws the trees: meshes of falling detail near the camera, impostors in tiles beyond.
use std::collections::{HashMap, HashSet};
use std::path::PathBuf;
use std::sync::mpsc::{Receiver, Sender, channel};
use std::sync::Arc;

use godot::classes::geometry_instance_3d::ShadowCastingSetting;
use godot::classes::multi_mesh::TransformFormat;
use godot::classes::{ArrayMesh, MultiMesh, MultiMeshInstance3D, QuadMesh, ShaderMaterial};
use godot::prelude::*;
use embrume_world::floor::THINGS;
use embrume_world::grid::{DEPTH, WIDTH, gap};
use embrume_world::pack::{TILE, TILES};

use crate::models::Models;
use crate::placing::{FLOATS, LEVELS, Placer, View};
use crate::world::EmbrumeWorld;

/// Farthest tile of impostors, in meters.
const FAR: f32 = 3200.0;
/// Up to this distance every tree of a tile is drawn; beyond, the tallest first.
const FULL: f32 = 700.0;
/// Widest crown and tallest plant, with the bend of the wind, in meters.
const CROWN: f32 = 22.0;
const TALLEST: f32 = 60.0;
/// Tiles asked at once from the worker.
const BATCH: usize = 6;

enum Ask {
    Near(View),
    Tile(usize),
}

enum Answer {
    Near(Vec<Vec<f32>>),
    Tile(usize, Vec<f32>),
}

struct Tile {
    node: Gd<MultiMeshInstance3D>,
    count: i32,
}

#[derive(GodotClass)]
#[class(init, base = Node3D)]
pub struct EmbrumeForest {
    base: Base<Node3D>,
    world: Option<Gd<EmbrumeWorld>>,
    models: Option<Models>,
    placer: Option<Arc<Placer>>,
    ask: Option<Sender<Ask>>,
    answers: Option<Receiver<Answer>>,
    /// One node per mesh of the models, in the order of [`Placer::slot`].
    near: Vec<Gd<MultiMeshInstance3D>>,
    waiting: bool,
    /// Where the eye was, in x, when those nodes were filled.
    placed: f32,
    last: Option<View>,
    tiles: HashMap<usize, Tile>,
    asked: HashSet<usize>,
    #[var]
    quality: f32,
    /// How far below its true place the farthest tile is drawn, in meters (`Horizon`).
    #[var]
    sinking: f32,
}

/// Moves a node whose plants stand about `own` by whole turns around the world, next to the eye.
fn copy_near(node: &mut Gd<MultiMeshInstance3D>, own: f32, eye: f32) {
    let by = eye + gap(eye, own) - own;
    if (node.get_position().x - by).abs() > 1.0 {
        node.set_position(Vector3::new(by, 0.0, 0.0));
    }
}

fn multimesh(mesh: &Gd<godot::classes::Mesh>) -> Gd<MultiMesh> {
    let mut m = MultiMesh::new_gd();
    m.set_transform_format(TransformFormat::TRANSFORM_3D);
    m.set_use_custom_data(true);
    m.set_mesh(mesh);
    m
}

/// The meshes of a model with their part in the shadows: the finest casts its own, and a
/// light one, its caster or else its last mesh, those of the others.
fn casters(meshes: &[Gd<ArrayMesh>], caster: Option<&Gd<ArrayMesh>>) -> Vec<(Gd<ArrayMesh>, ShadowCastingSetting)> {
    let last = if caster.is_some() { meshes.len() } else { meshes.len().saturating_sub(1) };
    let own = |k: usize| if k == 0 || k == last { ShadowCastingSetting::ON } else { ShadowCastingSetting::OFF };
    let mut out: Vec<_> = meshes.iter().enumerate().map(|(k, m)| (m.clone(), own(k))).collect();
    out.extend(caster.or(meshes.last()).map(|m| (m.clone(), ShadowCastingSetting::SHADOWS_ONLY)));
    out
}

/// A box around the plants of a list, so that the shadow passes skip those out of theirs.
fn bounds(data: &[f32]) -> Aabb {
    let (mut low, mut high) = (Vector3::splat(f32::MAX), Vector3::splat(f32::MIN));
    for row in data.chunks_exact(FLOATS) {
        let at = Vector3::new(row[3], row[7], row[11]);
        (low, high) = (low.coord_min(at), high.coord_max(at));
    }
    let room = Vector3::new(CROWN, 3.0, CROWN);
    low -= room;
    Aabb::new(low, high + room + Vector3::new(0.0, TALLEST, 0.0) - low)
}

fn fill(m: &mut Gd<MultiMesh>, data: &[f32]) {
    let count = (data.len() / FLOATS) as i32;
    // Growing by powers of two spares most reallocations.
    if m.get_instance_count() < count {
        m.set_instance_count((count as u32).next_power_of_two() as i32);
    }
    let room = m.get_instance_count() as usize * FLOATS;
    let mut buffer = data.to_vec();
    buffer.resize(room, 0.0);
    if room > 0 {
        m.set_buffer(&PackedFloat32Array::from(buffer));
    }
    m.set_visible_instance_count(count);
}

#[godot_api]
impl EmbrumeForest {
    /// Loads the plants of `folder` and starts drawing the forests of `world`.
    #[func]
    fn open(&mut self, world: Gd<EmbrumeWorld>, folder: GString) -> bool {
        let Some(land) = world.bind().land() else { return false };
        let models = match Models::open(&PathBuf::from(folder.to_string())) {
            Ok(m) => m,
            Err(e) => {
                godot_error!("{folder}: {e}");
                return false;
            }
        };
        let meshes: Vec<(usize, bool)> = models.meshes.iter().zip(&models.casters).map(|(m, c)| (m.len(), c.is_some())).collect();
        let placer = Arc::new(Placer::new(land, models.shapes.clone(), &meshes));
        for (mesh, setting) in models.meshes.iter().zip(&models.casters).flat_map(|(m, c)| casters(m, c.as_ref())) {
            let mut node = MultiMeshInstance3D::new_alloc();
            node.set_cast_shadows_setting(setting);
            node.set_multimesh(&multimesh(&mesh.clone().upcast()));
            node.set_visible(false);
            self.base_mut().add_child(&node);
            self.near.push(node);
        }
        let (ask, asks) = channel::<Ask>();
        let (reply, answers) = channel::<Answer>();
        let worker = placer.clone();
        std::thread::spawn(move || {
            for a in asks {
                let answer = match a {
                    Ask::Near(view) => Answer::Near(worker.near(&view)),
                    Ask::Tile(tile) => Answer::Tile(tile, worker.tile(tile)),
                };
                if reply.send(answer).is_err() {
                    break;
                }
            }
        });
        (self.ask, self.answers) = (Some(ask), Some(answers));
        (self.world, self.models, self.placer) = (Some(world), Some(models), Some(placer));
        if self.quality <= 0.0 {
            self.quality = 1.0;
        }
        true
    }

    /// Streams the plants around a camera; to be called every frame.
    #[func]
    fn follow(&mut self, eye: Vector3, forward: Vector3) {
        self.receive();
        let view = View { eye, forward, quality: self.quality };
        let moved = self.last.is_none_or(|l| l.eye.distance_to(eye) > 0.7 || l.forward.dot(forward) < 0.997 || l.quality != self.quality);
        if moved && !self.waiting && self.send(Ask::Near(view)) {
            self.waiting = true;
            self.last = Some(view);
            if let Some(m) = self.models.as_mut().and_then(|m| m.impostors.as_mut()) {
                m.set_shader_parameter("start", &(LEVELS[2] * self.quality).to_variant());
            }
        }
        self.stream(eye);
    }

    /// True once every tile in sight is drawn; at sea there may be none.
    #[func]
    fn settled(&self) -> bool {
        self.asked.is_empty() && !self.waiting && self.last.is_some()
    }

    /// Fells a tree: it is no longer drawn.
    #[func]
    fn fell(&mut self, id: i64) {
        let tile = self.world.as_ref().and_then(|w| w.bind().remove(id as usize));
        self.last = None;
        if let Some(t) = tile.filter(|t| self.tiles.contains_key(t)) {
            self.send(Ask::Tile(t));
        }
    }

    /// Looks at the ground anew, after a part of it was cleared.
    #[func]
    fn refresh(&mut self) {
        if let Some(p) = &self.placer {
            p.scenery.forget();
        }
        self.last = None;
    }

    /// The tufts of grass that give fibre around a place: cell, foot, kind and height.
    #[func]
    fn tufts(&self, at: Vector3, reach: f32) -> Array<VarDictionary> {
        let mut out = Array::new();
        for t in self.placer.iter().flat_map(|p| p.tufts(at, reach)) {
            let mut d = VarDictionary::new();
            d.set("cell", Vector2i::new(t.cell[0], t.cell[1]));
            d.set("at", t.at);
            d.set("key", t.key);
            d.set("height", t.height);
            out.push(&d);
        }
        out
    }

    /// Plucks the small plant of a cell: it is no longer drawn.
    #[func]
    fn pluck(&mut self, cell: Vector2i) {
        if let Some(p) = &self.placer {
            p.pluck([cell.x, cell.y]);
        }
        self.last = None;
    }

    /// Mesh, scale and turn a standing tree is drawn with, and its model in `flora.json`.
    #[func]
    fn look(&self, id: i64) -> VarDictionary {
        let mut out = VarDictionary::new();
        let (Some(p), Some(m)) = (&self.placer, &self.models) else { return out };
        if let Some((model, scale, yaw)) = p.look(id as usize)
            && let Some(mesh) = m.meshes[model].first()
        {
            out.set("mesh", mesh);
            out.set("scale", scale);
            out.set("yaw", yaw);
            out.set("trunk", m.shapes[model].trunk_radius * scale);
            out.set("crown", m.flora.models[model].crown_radius * scale);
            out.set("model", model as i32);
        }
        out
    }

    /// Mean linear colour of the foliage by species, for the forests seen from afar.
    #[func]
    fn colors(&self) -> PackedVector3Array {
        let Some(m) = &self.models else { return PackedVector3Array::new() };
        let count = m.shapes.iter().map(|s| s.species + 1).max().unwrap_or(0);
        let mut sum = vec![(Vector3::ZERO, 0.0_f32); count];
        for model in &m.flora.models {
            let [r, g, b] = model.color;
            let e = &mut sum[model.species];
            *e = (e.0 + Vector3::new(r, g, b), e.1 + 1.0);
        }
        sum.into_iter().map(|(c, n)| c / n.max(1.0)).collect()
    }

    /// Material of the bark of a species.
    #[func]
    fn bark(&self, species: i32) -> Option<Gd<ShaderMaterial>> {
        let m = self.models.as_ref()?;
        let model = m.shapes.iter().rposition(|s| s.species == species as usize)?;
        let level = m.flora.models[model].levels.iter().find(|l| !l.caster)?;
        let part = level.parts.iter().position(|p| !p.leaf)?;
        m.meshes[model].first()?.surface_get_material(part as i32)?.try_cast().ok()
    }

    /// Where a walker at `at` stands: stopped by rocks, stumps and fallen trunks, or on them.
    #[func]
    fn stand(&self, at: Vector3) -> Vector3 {
        self.placer.as_ref().map_or(at, |p| p.scenery.stand(at))
    }

    /// Whether a place is within `margin` meters of a rock, a stump or a fallen trunk.
    #[func]
    fn holds(&self, at: Vector3, margin: f32) -> bool {
        self.placer.as_ref().is_some_and(|p| p.scenery.holds(at, margin))
    }

    /// Kind of the rock, stump or fallen trunk that feet at `at` rest on; empty on the ground.
    #[func]
    fn under(&self, at: Vector3) -> GString {
        GString::from(self.placer.as_ref().and_then(|p| p.scenery.under(at)).map_or("", |kind| THINGS[kind]))
    }

    /// The rocks, stumps, fallen trunks and mushrooms around a place: kind, model, place, size.
    #[func]
    fn things(&self, at: Vector3, reach: f32) -> Array<VarDictionary> {
        let mut out = Array::new();
        let Some(p) = &self.placer else { return out };
        for l in p.scenery.near(at.x, at.z, reach).iter().flat_map(|plot| plot.iter()).filter(|l| l.at.distance_to(at) < reach) {
            let mut d = VarDictionary::new();
            d.set("what", THINGS[l.kind]);
            d.set("model", p.model(l) as i32);
            d.set("place", l.at);
            d.set("size", l.form.half * l.scale * 2.0);
            d.set("height", l.form.height * l.scale);
            d.set("along", l.along);
            out.push(&d);
        }
        out
    }

    /// The finest mesh of a thing, by its key.
    #[func]
    fn thing(&self, key: GString) -> Option<Gd<ArrayMesh>> {
        let m = self.models.as_ref()?;
        let model = m.flora.models.iter().position(|f| key == f.key.as_str())?;
        m.meshes[model].first().cloned()
    }

    #[func]
    fn statistics(&self) -> GString {
        let near: i32 = self.near.iter().filter_map(|n| n.get_multimesh()).map(|m| m.get_visible_instance_count().max(0)).sum();
        let far: i32 = self.tiles.values().filter_map(|t| t.node.get_multimesh()).map(|m| m.get_visible_instance_count()).sum();
        GString::from(&format!("{near} plants as meshes, {far} impostors in {} tiles", self.tiles.len()))
    }
}

impl EmbrumeForest {
    fn send(&self, ask: Ask) -> bool {
        self.ask.as_ref().is_some_and(|s| s.send(ask).is_ok())
    }

    fn receive(&mut self) {
        let answers: Vec<Answer> = self.answers.iter().flat_map(Receiver::try_iter).collect();
        for a in answers {
            match a {
                Answer::Near(slots) => {
                    self.waiting = false;
                    self.placed = self.last.map_or(0.0, |l| l.eye.x);
                    for (node, data) in self.near.iter_mut().zip(&slots) {
                        node.set_visible(!data.is_empty());
                        if let Some(mut m) = node.get_multimesh().filter(|_| !data.is_empty()) {
                            fill(&mut m, data);
                            node.set_custom_aabb(bounds(data));
                        }
                    }
                }
                Answer::Tile(tile, data) => self.show(tile, &data),
            }
        }
    }

    fn show(&mut self, tile: usize, data: &[f32]) {
        self.asked.remove(&tile);
        let Some(material) = self.models.as_ref().and_then(|m| m.impostors.clone()) else { return };
        let count = (data.len() / FLOATS) as i32;
        if !self.tiles.contains_key(&tile) {
            let mut quad = QuadMesh::new_gd();
            quad.set_size(Vector2::new(2.0, 2.0));
            let mut node = MultiMeshInstance3D::new_alloc();
            node.set_multimesh(&multimesh(&quad.upcast()));
            node.set_material_override(&material);
            node.set_cast_shadows_setting(ShadowCastingSetting::OFF);
            let corner = |k: usize| k as f32 * TILE - 20.0;
            let at = Vector3::new(corner(tile % TILES) - WIDTH * 0.5, -10.0 - self.sinking, corner(tile / TILES) - DEPTH * 0.5);
            node.set_custom_aabb(Aabb::new(at, Vector3::new(TILE + 40.0, 1100.0 + self.sinking, TILE + 40.0)));
            self.base_mut().add_child(&node);
            self.tiles.insert(tile, Tile { node, count });
        }
        if let Some(t) = self.tiles.get_mut(&tile) {
            t.count = count;
            if let Some(mut m) = t.node.get_multimesh().filter(|_| count > 0) {
                m.set_instance_count(count);
                m.set_buffer(&PackedFloat32Array::from(data));
            }
        }
    }

    /// Asks for the tiles that came into range, drops those that left it, and thins the
    /// far ones.
    fn stream(&mut self, eye: Vector3) {
        for node in &mut self.near {
            copy_near(node, self.placed, eye.x);
        }
        let Some(land) = self.world.as_ref().and_then(|w| w.bind().land()) else { return };
        let center = |k: usize| (k as f32 + 0.5) * TILE;
        let away = |t: usize| gap(eye.x, center(t % TILES) - WIDTH * 0.5).hypot(center(t / TILES) - DEPTH * 0.5 - eye.z);
        let far = FAR * self.quality.max(0.3);
        let mut wanted: Vec<(f32, usize)> = Land::tiles_near(eye.x, eye.z, far)
            .filter(|t| !self.tiles.contains_key(t) && !self.asked.contains(t) && !land.tile(*t).is_empty())
            .map(|t| (away(t), t))
            .filter(|(d, _)| *d < far)
            .collect();
        wanted.sort_by(|a, b| a.0.total_cmp(&b.0));
        for (_, t) in wanted.into_iter().take(BATCH.saturating_sub(self.asked.len())) {
            if self.send(Ask::Tile(t)) {
                self.asked.insert(t);
            }
        }
        self.tiles.retain(|t, tile| {
            let d = away(*t);
            if d > far + TILE {
                tile.node.queue_free();
                return false;
            }
            let own = center(*t % TILES) - WIDTH * 0.5;
            copy_near(&mut tile.node, own, eye.x);
            let share = (FULL / (d - TILE).max(1.0)).clamp(0.0, 1.0).powf(1.3);
            if let Some(mut m) = tile.node.get_multimesh().filter(|m| m.get_instance_count() > 0) {
                m.set_visible_instance_count((tile.count as f32 * share).ceil() as i32);
            }
            true
        });
    }
}

use crate::world::Land;
