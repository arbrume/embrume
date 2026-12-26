//! The landmarks for the scripts.
use embrume_world::landmark::{Form, surface};
use godot::classes::ArrayMesh;
use godot::classes::mesh::{ArrayType, PrimitiveType};
use godot::prelude::*;

/// The solids of `embrume_world::landmark`.
#[derive(GodotClass)]
#[class(no_init, base = RefCounted)]
pub struct EmbrumeLandmark;

#[godot_api]
impl EmbrumeLandmark {
    /// The surface of a form in cells of `cell` meters; none for a form that the ground makes by itself.
    #[func]
    fn mesh(form: GString, cell: f32) -> Option<Gd<ArrayMesh>> {
        let s = surface(Form::named(&form.to_string())?, cell);
        let vectors = |all: &[[f32; 3]]| all.iter().map(|p| Vector3::new(p[0], p[1], p[2])).collect::<PackedVector3Array>();
        let mut arrays = VarArray::new();
        arrays.resize(ArrayType::MAX.ord() as usize, &Variant::nil());
        arrays.set(ArrayType::VERTEX.ord() as usize, &vectors(&s.points).to_variant());
        arrays.set(ArrayType::NORMAL.ord() as usize, &vectors(&s.normals).to_variant());
        let triangles: PackedInt32Array = s.triangles.iter().map(|k| *k as i32).collect();
        arrays.set(ArrayType::INDEX.ord() as usize, &triangles.to_variant());
        let mut mesh = ArrayMesh::new_gd();
        mesh.add_surface_from_arrays(PrimitiveType::TRIANGLES, &arrays);
        Some(mesh)
    }

    /// How far a round body that stands at `at`, seen from the foot of the form, must move to be out of it.
    #[func]
    fn push(form: GString, at: Vector3, radius: f32) -> Vector3 {
        let out = Form::named(&form.to_string()).and_then(|f| f.push([at.x, at.y, at.z], radius));
        out.map_or(Vector3::ZERO, |[x, z]| Vector3::new(x, 0.0, z))
    }
}
