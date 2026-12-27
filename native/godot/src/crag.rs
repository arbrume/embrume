//! The cliffs of the first island for the scripts: their rock, their surface and the maps for the
//! shaders.
use std::sync::Arc;

use embrume_world::crags::{Crags, LEVELS, PARTS, PIECE, Piece, SAND};
use godot::classes::mesh::{ArrayType, PrimitiveType};
use godot::classes::{ArrayMesh, Image, image};
use godot::prelude::*;
use rayon::prelude::*;

use crate::cave::{free_way, pressed, roof};
use crate::world::{EmbrumeWorld, Land};

#[derive(GodotClass)]
#[class(init, base = RefCounted)]
pub struct EmbrumeCrag {
    land: Option<Arc<Land>>,
}

/// The arrays of a piece, before they go to the renderer.
struct Arrays {
    points: Vec<Vector3>,
    normals: Vec<Vector3>,
    colors: Vec<Color>,
    /// Height in the stack of beds, share of red sand.
    beds: Vec<Vector2>,
    /// Share of the sky that is seen.
    light: Vec<Vector2>,
    index: Vec<i32>,
}

impl Arrays {
    fn of(p: &Piece) -> Self {
        let half = 0.5 * PIECE;
        let each = |k: usize| f32::from(p.vertices[k].at[0]) / PARTS + half;
        let all = 0..p.vertices.len();
        let v = &p.vertices;
        let byte = |b: u8| f32::from(b) / 255.0;
        Self {
            points: all.map(|k| Vector3::new(each(k), f32::from(v[k].at[1]) / PARTS, f32::from(v[k].at[2]) / PARTS + half)).collect(),
            normals: v.iter().map(|v| Vector3::new(f32::from(v.normal[0]), f32::from(v.normal[1]), f32::from(v.normal[2])).normalized()).collect(),
            colors: v.iter().map(|v| Color::from_rgba(byte(v.color[0]), byte(v.color[1]), byte(v.color[2]), byte(v.color[3]))).collect(),
            beds: v.iter().map(|v| Vector2::new(f32::from(v.stratum) * 0.01, v.fill as f32 / 255.0)).collect(),
            light: v.iter().map(|v| Vector2::new(f32::from(v.normal[3]) / 127.0, 0.0)).collect(),
            // Front faces turn the other way in Godot.
            index: p.triangles.chunks_exact(3).flat_map(|t| [t[0], t[2], t[1]]).map(|k| k as i32).collect(),
        }
    }

    fn mesh(&self) -> Gd<ArrayMesh> {
        let mut arrays = VarArray::new();
        arrays.resize(ArrayType::MAX.ord() as usize, &Variant::nil());
        arrays.set(ArrayType::VERTEX.ord() as usize, &PackedVector3Array::from(self.points.as_slice()).to_variant());
        arrays.set(ArrayType::NORMAL.ord() as usize, &PackedVector3Array::from(self.normals.as_slice()).to_variant());
        arrays.set(ArrayType::COLOR.ord() as usize, &PackedColorArray::from(self.colors.as_slice()).to_variant());
        arrays.set(ArrayType::TEX_UV.ord() as usize, &PackedVector2Array::from(self.beds.as_slice()).to_variant());
        arrays.set(ArrayType::TEX_UV2.ord() as usize, &PackedVector2Array::from(self.light.as_slice()).to_variant());
        arrays.set(ArrayType::INDEX.ord() as usize, &PackedInt32Array::from(self.index.as_slice()).to_variant());
        let mut mesh = ArrayMesh::new_gd();
        mesh.add_surface_from_arrays(PrimitiveType::TRIANGLES, &arrays);
        mesh
    }
}

impl EmbrumeCrag {
    fn crags(&self) -> Option<&Crags> {
        self.land.as_ref()?.crags.as_ref()
    }

    fn clear(&self, p: Vector3) -> f32 {
        self.crags().map_or(9.0, |c| c.clearance(p.to_array()))
    }
}

#[godot_api]
impl EmbrumeCrag {
    /// Takes the cliffs of a world; false when it has none.
    #[func]
    fn open(&mut self, world: Gd<EmbrumeWorld>) -> bool {
        self.land = world.bind().land();
        self.crags().is_some()
    }

    /// Whether the ground of a place is told here: about the cliffs, on them and in their caves.
    #[func]
    fn holds(&self, at: Vector3) -> bool {
        self.crags().is_some_and(|c| c.covers(at.x, at.z))
    }

    /// The ground under feet at a place, no more than a step above them.
    #[func]
    fn floor(&self, at: Vector3) -> f32 {
        self.crags().map_or(at.y, |c| c.ground(at.to_array()))
    }

    /// Way up from that ground.
    #[func]
    fn up(&self, at: Vector3) -> Vector3 {
        self.crags().map_or(Vector3::UP, |c| Vector3::from_array(c.up(at.to_array())))
    }

    /// Height of the roof over a place, no more than 6 m up.
    #[func]
    fn roof(&self, at: Vector3) -> f32 {
        roof(at, |p| self.clear(p))
    }

    #[func]
    fn is_sand(&self, at: Vector3) -> bool {
        self.crags().is_some_and(|c| c.is_sand(at.to_array()))
    }

    /// Distance from a place to the rock or the sand, negative inside them, at most about 2 m.
    #[func]
    fn clearance(&self, at: Vector3) -> f32 {
        self.clear(at)
    }

    /// Moves a walker or a swimmer with the feet at `at` out of the rock.
    #[func]
    fn push_out(&self, at: Vector3) -> Vector3 {
        let mut place = at;
        for _ in 0..12 {
            let push = pressed(place, |p| self.clear(p));
            if push.length() < 1e-3 {
                break;
            }
            place += push * 0.6;
        }
        place
    }

    /// How far, and which way, a round body must move sideways to be out of the rock.
    #[func]
    fn push(&self, at: Vector3, radius: f32) -> Vector3 {
        let room = self.clear(at);
        let g = |d: Vector3| self.clear(at + d) - self.clear(at - d);
        let way = Vector3::new(g(Vector3::RIGHT * 0.3), 0.0, g(Vector3::BACK * 0.3));
        if room >= radius || way.length() < 1e-4 { Vector3::ZERO } else { way.normalized() * (radius - room) }
    }

    /// Share of the way between two places that keeps `margin` meters from the rock and the sand.
    #[func]
    fn free_way(&self, from: Vector3, to: Vector3, margin: f32) -> f32 {
        free_way(from, to, margin, |p| self.clear(p))
    }

    /// Sides of the cells of the levels of detail, in meters.
    #[func]
    fn levels() -> PackedFloat32Array {
        PackedFloat32Array::from(LEVELS.as_slice())
    }

    /// The surface in pieces: `corner`, `level`, or -1 for the sand in the caves, and `mesh`.
    #[func]
    fn pieces(&self) -> Array<VarDictionary> {
        let Some(c) = self.crags() else { return Array::new() };
        let ready: Vec<Arrays> = c.pieces.par_iter().map(Arrays::of).collect();
        (c.pieces.iter().zip(&ready))
            .map(|(p, arrays)| {
                let mut out = VarDictionary::new();
                out.set("corner", Vector3::new(c.middle[0] + p.corner[0] as f32, 0.0, c.middle[1] + p.corner[1] as f32));
                out.set("level", if p.level == SAND { -1 } else { p.level as i32 });
                out.set("mesh", &arrays.mesh());
                out
            })
            .collect()
    }

    /// Place of the first sample of the maps, and how many there are, one per meter; nothing without cliffs.
    #[func]
    fn frame(&self) -> Vector4 {
        self.crags().map_or(Vector4::ZERO, |c| {
            Vector4::new(c.middle[0] + c.low[0], c.middle[1] + c.low[1], c.size[0] as f32, c.size[1] as f32)
        })
    }

    /// Height of the sand and the bed, and distance to the edge of the cliffs, positive in the rock.
    #[func]
    fn ground_image(&self) -> Option<Gd<Image>> {
        let c = self.crags()?;
        let pairs: Vec<[u16; 2]> = (c.floor.par_iter().zip(&c.rim)).map(|(y, rim)| [half(f32::from(*y) * 0.01), half(f32::from(*rim) * 0.25)]).collect();
        let bytes = PackedByteArray::from(bytemuck::cast_slice::<[u16; 2], u8>(&pairs));
        Image::create_from_data(c.size[0] as i32, c.size[1] as i32, false, image::Format::RGH, &bytes)
    }

    /// Share of the sky that is seen from the sand and the bed.
    #[func]
    fn light_image(&self) -> Option<Gd<Image>> {
        let c = self.crags()?;
        Image::create_from_data(c.size[0] as i32, c.size[1] as i32, false, image::Format::R8, &PackedByteArray::from(c.light.as_slice()))
    }
}

/// The nearest number of 16 bits (IEEE 754 binary16) to one under 65 504; what is tiny becomes 0.
fn half(v: f32) -> u16 {
    let bits = v.to_bits() + 0x1000;
    let sign = (bits >> 16 & 0x8000) as u16;
    let exponent = (bits >> 23 & 0xFF) as i32 - 112;
    if exponent <= 0 { sign } else { sign | ((exponent as u32) << 10 | bits >> 13 & 0x3FF) as u16 }
}

#[cfg(test)]
mod tests {
    use super::half;

    #[test]
    fn heights_fit_16_bits() {
        for (v, bits) in [(0.0, 0), (1.0, 0x3C00), (-2.0, 0xC000), (0.5, 0x3800), (31.75, 0x4FF0), (2.0 / 3.0, 0x3955)] {
            assert_eq!(half(v), bits, "{v}");
        }
    }
}
