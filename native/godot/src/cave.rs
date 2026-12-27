//! The cave of the first island for the scripts: its walls, its floor and its light.
use std::sync::Arc;

use embrume_world::cave::{ARENA, CELL, CELLS, CHAMBER, Cave, DOOR, HALL, LIGHT_CELL, LIGHTS, LOW, hash3};
use embrume_world::climate::Biome;
use embrume_world::grid::smoothstep;
use godot::classes::mesh::{ArrayType, PrimitiveType};
use godot::classes::{ArrayMesh, Image, image};
use godot::prelude::*;

use crate::world::{EmbrumeWorld, Land};

/// Room that a body needs from its middle to a wall, in meters.
const ROOM: f32 = 0.36;
/// Heights over the feet at which a body meets the rock.
const BODY: [f32; 3] = [0.62, 1.1, 1.6];

/// How rock pushes a body with the feet at a place, by the distance from any place to it.
pub fn pressed(place: Vector3, clearance: impl Fn(Vector3) -> f32) -> Vector3 {
    let mut push = Vector3::ZERO;
    for up in BODY {
        let p = place + Vector3::UP * up;
        let room = clearance(p);
        if room < ROOM {
            let g = |d: Vector3| clearance(p + d) - clearance(p - d);
            let way = Vector3::new(g(Vector3::RIGHT * 0.25), 0.0, g(Vector3::BACK * 0.25));
            if way.length() > 1e-4 {
                push += way.normalized() * (ROOM - room).min(0.3);
            }
        }
    }
    push
}

/// Share of the way between two places that keeps `margin` meters clear.
pub fn free_way(from: Vector3, to: Vector3, margin: f32, clearance: impl Fn(Vector3) -> f32) -> f32 {
    let steps = (from.distance_to(to) / 0.1).ceil().max(1.0);
    (1..=steps as i32).find(|k| clearance(from.lerp(to, *k as f32 / steps)) < margin).map_or(1.0, |k| (k - 1) as f32 / steps)
}

/// Height of the roof over a place, no more than 6 m up.
pub fn roof(at: Vector3, clearance: impl Fn(Vector3) -> f32) -> f32 {
    (4..60).map(|k| k as f32 * 0.1).find(|up| clearance(at + Vector3::UP * *up) < 0.0).map_or(f32::INFINITY, |up| at.y + up)
}

struct Site {
    land: Arc<Land>,
    cave: Cave,
    /// Boulders about the mouth, on the ground of the hill: x, y, z and radius.
    boulders: Vec<Vector4>,
}

impl Site {
    fn local(&self, at: Vector3) -> [f32; 3] {
        self.cave.local([at.x, at.y, at.z])
    }

    fn world(&self, p: [f32; 3]) -> Vector3 {
        Vector3::from_array(self.cave.world(p))
    }

    /// Distance from a place to the rock or to the ground of the hill, negative inside them.
    fn clearance(&self, at: Vector3, shut: bool) -> f32 {
        let p = self.local(at);
        let over = 0.8 * (at.y - self.land.height(at.x, at.z));
        let air = -self.cave.distance(p);
        let air = if shut && p[0] > DOOR - 3.0 { air.min(DOOR - 0.3 - p[0]) } else { air };
        air.max(over)
    }

    /// Distance to the hollow where the ground of the hill is, negative where it is cut open.
    fn rim(&self, x: f32, z: f32) -> f32 {
        self.cave.distance(self.local(Vector3::new(x, self.land.height(x, z), z)))
    }

    /// Whether somebody at a place is in the cave, not on the hill over it.
    fn holds(&self, at: Vector3) -> bool {
        let p = self.local(at);
        if !Cave::covers(p, 0.3) {
            return false;
        }
        let over = at.y - self.land.height(at.x, at.z);
        let near = |up: f32| self.cave.distance([p[0], p[1], p[2] + up]);
        if over < -0.7 { near(0.9).min(near(0.2)) < 2.5 } else { over < 3.0 && self.rim(at.x, at.z) < 0.0 }
    }
}

#[derive(GodotClass)]
#[class(init, base = RefCounted)]
pub struct EmbrumeCave {
    site: Option<Site>,
    /// Whether the slab before the chamber stands in its place.
    #[var]
    shut: bool,
}

#[godot_api]
impl EmbrumeCave {
    /// Finds the place of the cave below `top` and works out its rock; false when no slope there has
    /// room for it. Nothing of the world grows in its mouth any more.
    #[func]
    fn carve(&mut self, world: Gd<EmbrumeWorld>, top: Vector3) -> bool {
        self.site = None;
        let Some(land) = world.bind().land() else { return false };
        let height = |x: f32, z: f32| land.height(x, z);
        let wet = |x: f32, z: f32| f32::from(land.ground[Land::cell(x, z)][3]) / 255.0;
        let near: Vec<[f32; 2]> = world.bind().trees_near(top.x, top.z, 520.0).as_slice().iter().map(|t| [t.x, t.y]).collect();
        let trees = |x: f32, z: f32| near.iter().filter(|t| (t[0] - x).hypot(t[1] - z) < 6.0).count();
        // The world may tell where the cave is; an older one leaves the choice to the rule.
        let told = land.meta.sites.iter().find(|s| s.form == "cave").and_then(|s| {
            Cave::find_at(height, wet, [s.place[0], s.place[2]], s.toward.map(|v| -v))
        });
        let Some((at, inward, side)) = told.or_else(|| Cave::find(height, wet, trees, [top.x, top.z])) else { return false };
        let cave = Cave::new(height, at, inward, side);
        let mut site = Site { land: land.clone(), cave, boulders: Vec::new() };
        site.boulders = site.frame_mouth();
        let mouth = Vector3::from_array(site.cave.mouth);
        let in_way: Vec<i64> = world
            .bind()
            .trees_near(mouth.x, mouth.z, 34.0)
            .as_slice()
            .iter()
            .filter(|t| site.rim(t.x, t.y) < 1.6 || site.before(t.x, t.y))
            .map(|t| t.w as i64)
            .collect();
        for id in in_way {
            world.bind().remove(id as usize);
        }
        if let Ok(mut bare) = land.bare.write() {
            *bare = Some(site.clearing());
        }
        self.site = Some(site);
        self.shut = true;
        true
    }

    /// Whether somebody at a place is in the cave, not on the hill over it.
    #[func]
    fn holds(&self, at: Vector3) -> bool {
        self.site.as_ref().is_some_and(|s| s.holds(at))
    }

    /// Whether a place is in the cave or about its mouth.
    #[func]
    fn near(&self, at: Vector3) -> bool {
        self.site.as_ref().is_some_and(|s| Cave::covers(s.local(at), 0.3) && (s.holds(at) || s.rim(at.x, at.z) < 2.5))
    }

    /// The floor under feet at a place of the cave.
    #[func]
    fn floor(&self, at: Vector3) -> f32 {
        let Some(s) = &self.site else { return at.y };
        s.cave.floor(s.local(at)).map_or(at.y, |h| h + s.cave.mouth[1])
    }

    /// The same for a place told without its height, as `EmbrumeWorld.height`.
    #[func]
    fn height(&self, x: f32, z: f32) -> f32 {
        let Some(s) = &self.site else { return 0.0 };
        let p = s.local(Vector3::new(x, 0.0, z));
        let mean = Cave::level(p[0], p[1]);
        s.cave.floor([p[0], p[1], mean]).map_or(mean, |h| h) + s.cave.mouth[1]
    }

    /// Upward direction of the floor, as `EmbrumeWorld.normal`.
    #[func]
    fn normal(&self, x: f32, z: f32) -> Vector3 {
        let g = 0.4;
        let dx = self.height(x + g, z) - self.height(x - g, z);
        let dz = self.height(x, z + g) - self.height(x, z - g);
        Vector3::new(-dx, 2.0 * g, -dz).normalized()
    }

    /// Height of the roof over a place, no more than 6 m up.
    #[func]
    fn roof(&self, at: Vector3) -> f32 {
        roof(at, |p| self.clearance(p))
    }

    /// Distance from a place to the rock or the ground, negative inside them.
    #[func]
    fn clearance(&self, at: Vector3) -> f32 {
        self.site.as_ref().map_or(9.0, |s| s.clearance(at, self.shut))
    }

    /// Moves a walker with the feet at `at` out of the walls.
    #[func]
    fn push_out(&self, at: Vector3) -> Vector3 {
        let Some(s) = &self.site else { return at };
        let mut place = at;
        for _ in 0..12 {
            let mut push = Vector3::ZERO;
            for b in &s.boulders {
                let off = Vector3::new(place.x - b.x, 0.0, place.z - b.z);
                let room = 0.8 * b.w + 0.27 - off.length();
                if room > 0.0 && off.length() > 0.01 && (place.y - b.y).abs() < 0.8 * b.w && !s.holds(place) {
                    push += off.normalized() * room.min(0.3);
                }
            }
            push += pressed(place, |p| s.clearance(p, self.shut));
            if push.length() < 1e-3 {
                break;
            }
            place += push * 0.6;
        }
        place
    }

    /// Share of the way between two places that keeps `margin` meters from the rock and the ground.
    #[func]
    fn free_way(&self, from: Vector3, to: Vector3, margin: f32) -> f32 {
        free_way(from, to, margin, |p| self.clearance(p))
    }

    /// Share of the light of the sky that comes to a place, 1 in the open.
    #[func]
    fn daylight(&self, at: Vector3) -> f32 {
        self.site.as_ref().map_or(1.0, |s| s.cave.light_at(s.local(at)))
    }

    /// Whether some of the open air can be seen from a place in the cave.
    #[func]
    fn sees_out(&self, eye: Vector3) -> bool {
        let Some(s) = self.site.as_ref().filter(|s| s.holds(eye)) else { return true };
        let p = s.local(eye);
        if p[0] < 14.0 {
            return true;
        }
        let points = (-3..=3).flat_map(|j| (0..6).map(move |k| [4.0, j as f32 * 0.8, 0.3 + k as f32 * 0.7]));
        points.into_iter().any(|to| {
            let long = (0..3).map(|k| (to[k] - p[k]).powi(2)).sum::<f32>().sqrt();
            let steps = (long / 0.25) as i32;
            (1..steps).all(|k| s.cave.distance([0, 1, 2].map(|i| p[i] + (to[i] - p[i]) * k as f32 / steps as f32)) < 0.25)
        })
    }

    /// The places of the cave in the world: `mouth`, `inward`, `hall`, `arena`, `pillars` (x and z the
    /// place, y the radius), `chamber`, `door`, and the `passage` to walk.
    #[func]
    fn places(&self) -> VarDictionary {
        let mut out = VarDictionary::new();
        let Some(s) = &self.site else { return out };
        let on_floor = |p: [f32; 3]| {
            let h = s.cave.floor([p[0], p[1], p[2] + 0.3]).unwrap_or(p[2]);
            s.world([p[0], p[1], h])
        };
        out.set("mouth", s.world([0.0, 0.0, 0.0]));
        out.set("inward", Vector3::from_array(s.cave.way([1.0, 0.0, 0.0])));
        out.set("hall", on_floor(HALL));
        out.set("arena", ARENA);
        let pillars: Array<Vector3> = s.cave.pillars().iter().map(|(p, r)| { let w = s.world(*p); Vector3::new(w.x, *r, w.z) }).collect();
        out.set("pillars", &pillars);
        out.set("chamber", on_floor(CHAMBER));
        out.set("door", on_floor([DOOR, 0.0, HALL[2]]));
        let passage: PackedVector3Array = Cave::passage().map(|p| if p[0] < 0.0 { let w = s.world(p); Vector3::new(w.x, s.land.height(w.x, w.z), w.z) } else { on_floor(p) }).collect();
        out.set("passage", &passage);
        out
    }

    /// The place on the wall that one meets from `from` along a way, or `from` itself.
    #[func]
    fn wall(&self, from: Vector3, way: Vector3) -> Vector3 {
        (1..400).map(|k| from + way * (k as f32 * 0.05)).find(|p| self.clearance(*p) < 0.0).unwrap_or(from)
    }

    /// Way out of the rock at a place near a wall.
    #[func]
    fn face(&self, at: Vector3) -> Vector3 {
        let Some(s) = &self.site else { return Vector3::UP };
        Vector3::from_array(s.cave.way(s.cave.slope(s.local(at)).map(|v| -v))).normalized()
    }

    /// The walls: points, normals and, in the colour, the light of the sky and the shade of the folds.
    #[func]
    fn mesh(&self) -> Option<Gd<ArrayMesh>> {
        let s = self.site.as_ref()?;
        // What stands out over the hill is cut off by the shader, along the very ground.
        let (points, triangles) = s.cave.surface(|p| {
            let w = s.world(p);
            w.y < s.land.height(w.x, w.z) + 1.0
        });
        let mut normals = PackedVector3Array::new();
        let mut colors = PackedColorArray::new();
        for p in &points {
            let out = s.cave.slope(*p).map(|v| -v);
            normals.push(Vector3::from_array(s.cave.way(out)));
            let at = |d: f32| std::array::from_fn::<f32, 3, _>(|k| p[k] + out[k] * d);
            // How much of the room a flat wall would have is open before this place.
            let open: f32 = [0.4, 1.0, 2.2].iter().map(|d| (-s.cave.distance(at(*d)) / d).clamp(0.0, 1.0)).sum::<f32>() / 3.0;
            colors.push(Color::from_rgb(s.cave.light_at(at(0.5)), open, 0.0));
        }
        let mut arrays = VarArray::new();
        arrays.resize(ArrayType::MAX.ord() as usize, &Variant::nil());
        arrays.set(ArrayType::VERTEX.ord() as usize, &points.iter().map(|p| s.world(*p)).collect::<PackedVector3Array>().to_variant());
        arrays.set(ArrayType::NORMAL.ord() as usize, &normals.to_variant());
        arrays.set(ArrayType::COLOR.ord() as usize, &colors.to_variant());
        // From (along, aside, up) to (x, y, z) triangles turn over, and once more in a mirrored cave.
        let plain = s.cave.side < 0.0;
        let index: PackedInt32Array = triangles.iter().flat_map(|t| if plain { [t[0], t[1], t[2]] } else { [t[0], t[2], t[1]] }).map(|k| k as i32).collect();
        arrays.set(ArrayType::INDEX.ord() as usize, &index.to_variant());
        let mut mesh = ArrayMesh::new_gd();
        mesh.add_surface_from_arrays(PrimitiveType::TRIANGLES, &arrays);
        Some(mesh)
    }

    /// Mouth and side in the first, way in and size of the cells of light in the second, for `daylight`
    /// of the shaders.
    #[func]
    fn frame(&self) -> PackedVector4Array {
        self.site.iter().flat_map(|s| {
            let ([x, y, z], [c, d]) = (s.cave.mouth, s.cave.inward);
            [Vector4::new(x, y, z, s.cave.side), Vector4::new(c, d, 1.0 / LIGHT_CELL, 0.0)]
        }).collect()
    }

    /// The first corner of the maps of the cave, in its frame.
    #[func]
    fn corner(&self) -> Vector3 {
        Vector3::from_array(LOW)
    }

    /// The light of the sky by slices from the lowest up, one float per cell.
    #[func]
    fn light_images(&self) -> Array<Gd<Image>> {
        let Some(s) = &self.site else { return Array::new() };
        let [n, m, _] = LIGHTS;
        s.cave.light.chunks(n * m).filter_map(|slice| {
            let bytes = PackedByteArray::from(bytemuck::cast_slice::<f32, u8>(slice));
            Image::create_from_data(n as i32, m as i32, false, image::Format::RF, &bytes)
        }).collect()
    }

    /// Distance of the ground of the hill to the hollow, which cuts it open where it is negative.
    #[func]
    fn rim_image(&self) -> Option<Gd<Image>> {
        let s = self.site.as_ref()?;
        let [n, m, _] = CELLS;
        let rims: Vec<f32> = (0..n * m).map(|k| {
            let w = s.world([LOW[0] + (k % n) as f32 * CELL, LOW[1] + (k / n) as f32 * CELL, 0.0]);
            s.rim(w.x, w.z)
        }).collect();
        Image::create_from_data(n as i32, m as i32, false, image::Format::RF, &PackedByteArray::from(bytemuck::cast_slice::<f32, u8>(&rims)))
    }

    /// Boulders that stand about the mouth: x, y, z and radius of each.
    #[func]
    fn boulders(&self) -> PackedVector4Array {
        self.site.iter().flat_map(|s| s.boulders.iter().copied()).collect()
    }

    /// The nearest large island of the cool woods from a place, or the nearest large one.
    #[func]
    fn next_island(world: Gd<EmbrumeWorld>, from: Vector3) -> Vector3 {
        let Some(land) = world.bind().land() else { return from };
        let biome = |x: f32, z: f32| land.biome[Land::cell(x, z)];
        embrume_world::isles::next(|x, z| land.height(x, z), biome, [from.x, from.z], 2.5, Biome::Boreal)
            .map_or(from, |[x, z]| Vector3::new(x, land.height(x, z), z))
    }

    /// The world as a relief `wide` meters from west to east, about its middle: heights raised so that
    /// the islands stand out, and the sea cut `deep` meters down.
    #[func]
    fn relief(world: Gd<EmbrumeWorld>, wide: f32, deep: f32) -> Option<Gd<ArrayMesh>> {
        const N: usize = 385;
        const M: usize = 193;
        let land = world.bind().land()?;
        let step = wide / (N - 1) as f32;
        let turn = embrume_world::grid::WIDTH / (N - 1) as f32;
        let lift = |i: i32, j: i32| {
            let at = |v: i32, n: usize| (v as f32 - (n / 2) as f32) * turn;
            let y = land.height(at(i, N), at(j.clamp(0, M as i32 - 1), M));
            if y > 0.0 { deep * (0.45 + 0.9 * (y / 500.0).min(1.2).sqrt()) } else { -deep * 0.25 * (-y / 120.0).min(1.0) }
        };
        let mut points = PackedVector3Array::new();
        let mut normals = PackedVector3Array::new();
        let mut colors = PackedColorArray::new();
        let mut index = PackedInt32Array::new();
        for (j, i) in (0..M as i32).flat_map(|j| (0..N as i32).map(move |i| (j, i))) {
            points.push(Vector3::new((i as f32 - (N / 2) as f32) * step, lift(i, j), (j as f32 - (M / 2) as f32) * step));
            normals.push(Vector3::new(lift(i - 1, j) - lift(i + 1, j), 2.0 * step, lift(i, j - 1) - lift(i, j + 1)).normalized());
            let dry = lift(i, j) > 0.0;
            colors.push(if dry { Color::from_rgb(0.52, 0.49, 0.44) } else { Color::from_rgb(0.24, 0.24, 0.24) });
            if i + 1 < N as i32 && j + 1 < M as i32 {
                let a = j * N as i32 + i;
                let b = a + N as i32;
                for k in [a, a + 1, b + 1, a, b + 1, b] {
                    index.push(k);
                }
            }
        }
        let mut arrays = VarArray::new();
        arrays.resize(ArrayType::MAX.ord() as usize, &Variant::nil());
        arrays.set(ArrayType::VERTEX.ord() as usize, &points.to_variant());
        arrays.set(ArrayType::NORMAL.ord() as usize, &normals.to_variant());
        arrays.set(ArrayType::COLOR.ord() as usize, &colors.to_variant());
        arrays.set(ArrayType::INDEX.ord() as usize, &index.to_variant());
        let mut mesh = ArrayMesh::new_gd();
        mesh.add_surface_from_arrays(PrimitiveType::TRIANGLES, &arrays);
        Some(mesh)
    }
}

/// Ground on which nothing grows or lies: about the mouth, and on the last steps to it.
pub struct Clearing {
    mouth: [f32; 2],
    inward: [f32; 2],
}

impl Clearing {
    pub fn holds(&self, x: f32, z: f32) -> bool {
        let (dx, dz) = (x - self.mouth[0], z - self.mouth[1]);
        let (a, s) = (dx * self.inward[0] + dz * self.inward[1], dz * self.inward[0] - dx * self.inward[1]);
        (-4.0..8.5).contains(&a) && s.abs() < 3.6
    }
}

impl Site {
    /// Boulders along the edge of the mouth, the large ones over its brow, none in the way in.
    fn frame_mouth(&self) -> Vec<Vector4> {
        let mut out: Vec<Vector4> = Vec::new();
        for k in 0..900 {
            let r = |d: i32| hash3(k, d, 7, 911);
            let p = [-2.5 + 13.5 * r(0), 16.0 * (r(1) - 0.5), 0.0];
            let brow = smoothstep(1.0, 4.5, p[0]);
            // The first come large, the others fill in between.
            let radius = if k < 300 { 0.75 + 0.35 * r(2) + brow * (0.55 + 0.7 * r(3)) } else { 0.2 + 0.5 * r(2) * r(3) };
            let w = self.world(p);
            let rim = self.rim(w.x, w.z);
            // On a steep face only small ones hold, sunk into it.
            let g = |dx: f32, dz: f32| self.land.height(w.x + dx, w.z + dz) - self.land.height(w.x - dx, w.z - dz);
            let steep = g(1.5, 0.0).hypot(g(0.0, 1.5)) / 3.0;
            if steep * radius > 1.0 {
                continue;
            }
            let clear = out.iter().all(|b| (b.x - w.x).hypot(b.z - w.z) > 0.62 * (b.w + radius));
            let sill = p[0] < 0.8 && p[1].abs() < 3.4;
            if (0.5 * radius..0.5 * radius + if k < 300 { 0.6 } else { 1.8 }).contains(&rim) && clear && !sill {
                out.push(Vector4::new(w.x, self.land.height(w.x, w.z) - (0.05 + 0.45 * steep.min(1.2)) * radius, w.z, radius));
            }
        }
        out
    }

    fn clearing(&self) -> Clearing {
        Clearing { mouth: [self.cave.mouth[0], self.cave.mouth[2]], inward: self.cave.inward }
    }

    /// Whether a tree at a place would hide the mouth from below the slope.
    fn before(&self, x: f32, z: f32) -> bool {
        let p = self.local(Vector3::new(x, 0.0, z));
        (-30.0..8.5).contains(&p[0]) && p[1].abs() < 4.5 + 0.22 * (-p[0]).max(0.0)
    }
}
