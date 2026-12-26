//! The floating ice for the scripts: what it looks like and what it stops.
use std::f32::consts::TAU;
use std::sync::Arc;

use embrume_world::berg;
use embrume_world::grid::{DEPTH, WIDTH, gap};
use embrume_world::ice::{self, BERG, Berg, CORNERS, FLOE, Floe, SHAPES};
use godot::classes::ArrayMesh;
use godot::classes::mesh::{ArrayCustomFormat, ArrayFormat, ArrayType, PrimitiveType};
use godot::obj::EngineBitfield;
use godot::prelude::*;

use crate::world::{EmbrumeWorld, Land};

/// Lowest part of a floe that is drawn, under the water, in meters.
const KEEL: f32 = -0.7;

/// The floes and icebergs, which follow from the place alone, and stand where the sea is deep.
#[derive(GodotClass)]
#[class(no_init, base = RefCounted)]
pub struct EmbrumeIce {
    land: Arc<Land>,
}

impl EmbrumeIce {
    /// Whether an iceberg has enough water: the others would have run aground farther out.
    fn afloat(&self, b: &Berg) -> bool {
        (0..5).all(|k| {
            let (s, c) = (k as f32 * TAU / 4.0).sin_cos();
            let r = if k == 4 { 0.0 } else { b.radius };
            self.land.height(b.at[0] + c * r, b.at[1] + s * r) < -0.6 * b.height
        })
    }
}

/// Points, normals, middles and triangles of a mesh of floes.
#[derive(Default)]
struct Plates {
    points: Vec<Vector3>,
    normals: Vec<Vector3>,
    /// Middle, radius and freeboard of the floe of each point.
    floes: Vec<f32>,
    triangles: Vec<i32>,
}

impl Plates {
    fn point(&mut self, at: Vector3, normal: Vector3, own: [f32; 4]) -> i32 {
        self.points.push(at);
        self.normals.push(normal);
        self.floes.extend(own);
        self.points.len() as i32 - 1
    }

    /// A plate with a rim that pressure has raised here and there, and its side.
    fn add(&mut self, f: &Floe, from: [f32; 2], fine: bool) {
        let middle = [gap(from[0], f.at[0]), f.at[1] - from[1]];
        let own = [middle[0], middle[1], f.radius(), f.free];
        let corner = |k: usize, share: f32, y: f32| {
            let (s, c) = (f.turn + (k % CORNERS) as f32 * TAU / CORNERS as f32).sin_cos();
            let r = f.reach[k % CORNERS] * share;
            Vector3::new(middle[0] + c * r, y, middle[1] + s * r)
        };
        let top = self.point(Vector3::new(middle[0], f.free, middle[1]), Vector3::UP, own);
        let rim: Vec<i32> = (0..CORNERS)
            .map(|k| {
                let ridge = if fine { 0.35 * (f.reach[k] * 7.3).fract().powi(3) } else { 0.0 };
                self.point(corner(k, if fine { 0.95 } else { 1.0 }, f.free + ridge), Vector3::UP, own)
            })
            .collect();
        for k in 0..CORNERS {
            self.triangles.extend([top, rim[k], rim[(k + 1) % CORNERS]]);
        }
        if !fine {
            return;
        }
        for k in 0..CORNERS {
            let (a, b) = (corner(k, 1.0, 0.75 * f.free), corner(k + 1, 1.0, 0.75 * f.free));
            let way = b - a;
            let out = Vector3::new(way.z, 0.0, -way.x).normalized();
            let slant = (out + Vector3::UP).normalized();
            let (h, i) = (self.point(a, slant, own), self.point(b, slant, own));
            self.triangles.extend([rim[k], h, i, rim[k], i, rim[(k + 1) % CORNERS]]);
            let down = |p: Vector3| Vector3::new(p.x, KEEL, p.z);
            let q = [a, b, down(a), down(b)].map(|p| self.point(p, out, own));
            self.triangles.extend([q[0], q[2], q[1], q[1], q[2], q[3]]);
        }
    }

    fn mesh(self) -> Option<Gd<ArrayMesh>> {
        if self.points.is_empty() {
            return None;
        }
        let mut arrays = VarArray::new();
        arrays.resize(ArrayType::MAX.ord() as usize, &Variant::nil());
        arrays.set(ArrayType::VERTEX.ord() as usize, &PackedVector3Array::from(self.points).to_variant());
        arrays.set(ArrayType::NORMAL.ord() as usize, &PackedVector3Array::from(self.normals).to_variant());
        arrays.set(ArrayType::CUSTOM0.ord() as usize, &PackedFloat32Array::from(self.floes).to_variant());
        arrays.set(ArrayType::INDEX.ord() as usize, &PackedInt32Array::from(self.triangles).to_variant());
        let custom = ArrayFormat::from_ord((ArrayCustomFormat::RGBA_FLOAT.ord() as u64) << ArrayFormat::CUSTOM0_SHIFT.ord());
        let mut mesh = ArrayMesh::new_gd();
        mesh.add_surface_from_arrays_ex(PrimitiveType::TRIANGLES, &arrays).flags(custom).done();
        Some(mesh)
    }
}

#[godot_api]
impl EmbrumeIce {
    /// The ice of a loaded world.
    #[func]
    fn of(world: Gd<EmbrumeWorld>) -> Option<Gd<Self>> {
        let land = world.bind().land()?;
        Some(Gd::from_object(Self { land }))
    }

    /// The floes of the column of the map from `x` on, `wide` meters, in the north or the
    /// south; their points count from `(x, 0)`. From afar they are plates without sides.
    #[func]
    fn floes(&self, x: f32, wide: f32, south: bool, fine: bool) -> Option<Gd<ArrayMesh>> {
        let side = WIDTH / ice::columns(FLOE) as f32;
        let (first, last) = (((x + 0.5 * WIDTH) / side).ceil() as i32, ((x + wide + 0.5 * WIDTH) / side).ceil() as i32);
        let rows = (DEPTH / side) as i32;
        let near_pole = (2900.0 / side) as i32;
        let mut out = Plates::default();
        for j in if south { rows - near_pole..rows } else { 0..near_pole } {
            for i in first..last {
                if let Some(f) = Floe::of(i, j).filter(|f| self.land.height(f.at[0], f.at[1]) < -0.8) {
                    out.add(&f, [x, 0.0], fine);
                }
            }
        }
        out.mesh()
    }

    /// Icebergs of the same column: x and z, the shape, the turn, the radius and the height.
    #[func]
    fn bergs(&self, x: f32, wide: f32, south: bool) -> PackedVector4Array {
        let side = WIDTH / ice::columns(BERG) as f32;
        let (first, last) = (((x + 0.5 * WIDTH) / side).ceil() as i32, ((x + wide + 0.5 * WIDTH) / side).ceil() as i32);
        let rows = (DEPTH / side) as i32;
        let mut out = PackedVector4Array::new();
        for j in if south { rows - 10..rows } else { 0..10 } {
            for b in (first..last).filter_map(|i| Berg::of(i, j)).filter(|b| self.afloat(b)) {
                out.push(Vector4::new(b.at[0], b.at[1], b.shape as f32, b.turn));
                out.push(Vector4::new(b.radius, b.height, 0.0, 0.0));
            }
        }
        out
    }

    /// The meshes of the shapes of icebergs, one unit wide and high.
    #[func]
    fn shapes() -> Array<Gd<ArrayMesh>> {
        (0..SHAPES)
            .map(|shape| {
                let mut arrays = VarArray::new();
                arrays.resize(ArrayType::MAX.ord() as usize, &Variant::nil());
                let faces = berg::mesh(shape);
                let points: PackedVector3Array = faces.iter().flatten().map(|p| Vector3::new(p[0], p[1], p[2])).collect();
                // Ice breaks in flat faces: every corner has the normal of its own triangle.
                let normals: PackedVector3Array = faces
                    .iter()
                    .flat_map(|f| {
                        let [a, b, c] = f.map(|p| Vector3::new(p[0], p[1], p[2]));
                        [(c - a).cross(b - a).try_normalized().unwrap_or(Vector3::UP); 3]
                    })
                    .collect();
                arrays.set(ArrayType::VERTEX.ord() as usize, &points.to_variant());
                arrays.set(ArrayType::NORMAL.ord() as usize, &normals.to_variant());
                let mut mesh = ArrayMesh::new_gd();
                mesh.add_surface_from_arrays(PrimitiveType::TRIANGLES, &arrays);
                mesh
            })
            .collect()
    }

    /// What a round body runs into: the way out in x and z, and in y how deep it is in the ice;
    /// zero where the water is free. Swimmers climb the floes, so only the rest stops them.
    #[func]
    fn touch(&self, x: f32, z: f32, radius: f32, floes: bool) -> Vector3 {
        ice::touch(x, z, radius, floes, |b| self.afloat(b)).map_or(Vector3::ZERO, |(deep, out)| Vector3::new(out[0], deep, out[1]))
    }

    /// The floe under a place: x and z of its middle, its radius and its freeboard; zero for none.
    #[func]
    fn floe(&self, x: f32, z: f32) -> Vector4 {
        ice::floe_at(x, z).filter(|f| self.land.height(f.at[0], f.at[1]) < -0.8).map_or(Vector4::ZERO, |f| Vector4::new(f.at[0], f.at[1], f.radius(), f.free))
    }

    /// Meters from the front of the nearest shelf, positive on the ice.
    #[func]
    fn inside(x: f32, z: f32) -> f32 {
        ice::inside(x, z)
    }
}
