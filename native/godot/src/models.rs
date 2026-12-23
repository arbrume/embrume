//! The plant models of `flora.json` and `flora.bin` as Godot meshes and materials.
use std::path::Path;

use godot::classes::mesh::{ArrayCustomFormat, ArrayFormat, ArrayType, PrimitiveType};
use godot::classes::{ArrayMesh, Image, ImageTexture, Material, Shader, ShaderMaterial, Texture2DArray, image};
use godot::obj::EngineBitfield;
use godot::prelude::*;
use embrume_world::flora::{Flora, Level, Part, Span, Texture};
use embrume_world::floor::THINGS;
use embrume_world::rounding::Rounded;
use embrume_world::species::{PLANTS, UNDERGROWTH};

/// How far the bark of the first two levels may stray from a round trunk, in meters: about
/// two pixels at 2 m and at 9 m on a screen 1080 pixels high.
const ROUND: [f32; 2] = [0.005, 0.02];

/// What the placement of a model needs, without any engine object.
#[derive(Debug, Clone)]
pub struct Shape {
    pub species: usize,
    pub height: f32,
    pub trunk_radius: f32,
    /// Half its longest side, for a thing that is no plant.
    pub half: f32,
    /// Layer of its impostor, height of its center and radius.
    pub impostor: Option<[f32; 3]>,
}

pub struct Models {
    pub shapes: Vec<Shape>,
    /// Meshes of each model, from the finest.
    pub meshes: Vec<Vec<Gd<ArrayMesh>>>,
    /// Meshes that only cast the shadow of a model, for those that have one.
    pub casters: Vec<Option<Gd<ArrayMesh>>>,
    pub impostors: Option<Gd<ShaderMaterial>>,
    /// The description read from `flora.json`.
    pub flora: Flora,
}

struct Loader {
    bytes: Vec<u8>,
    flora: Flora,
    textures: Vec<Option<Gd<ImageTexture>>>,
    bark: Gd<Shader>,
    leaf: Gd<Shader>,
    /// Surface of rocks and dead wood, and the tufts of moss on them.
    thing: Gd<Shader>,
    tuft: Gd<Shader>,
}

type Fallible<T> = Result<T, Box<dyn std::error::Error>>;

impl Loader {
    fn slice(&self, s: Span) -> &[u8] {
        &self.bytes[s.at as usize..(s.at + s.bytes) as usize]
    }

    fn floats<const N: usize>(&self, s: Span) -> Vec<[f32; N]> {
        self.slice(s)
            .chunks_exact(4 * N)
            .map(|c| std::array::from_fn(|k| f32::from_le_bytes([c[4 * k], c[4 * k + 1], c[4 * k + 2], c[4 * k + 3]])))
            .collect()
    }

    fn image(&self, t: &Texture) -> Option<Gd<Image>> {
        let bytes = PackedByteArray::from(self.slice(t.span));
        let format = if t.one_bit { image::Format::DXT1 } else { image::Format::DXT5 };
        Image::create_from_data(t.width as i32, t.height as i32, true, format, &bytes)
    }

    fn texture(&mut self, index: usize) -> Option<Gd<ImageTexture>> {
        if self.textures[index].is_none() {
            let image = self.image(&self.flora.textures[index])?;
            self.textures[index] = ImageTexture::create_from_image(&image);
        }
        self.textures[index].clone()
    }

    fn material(&mut self, part: &Part, thing: bool) -> Gd<ShaderMaterial> {
        let mut m = ShaderMaterial::new_gd();
        m.set_shader(match (thing, part.leaf) {
            (false, false) => &self.bark,
            (false, true) => &self.leaf,
            (true, false) => &self.thing,
            (true, true) => &self.tuft,
        });
        let [r, g, b, _] = part.base_color;
        m.set_shader_parameter("base_color", &Vector3::new(r, g, b).to_variant());
        m.set_shader_parameter("base_roughness", &part.roughness.to_variant());
        m.set_shader_parameter("cutoff", &part.cutoff.unwrap_or(0.0).to_variant());
        for (name, index) in [("albedo_map", part.albedo), ("normal_map", part.normal)] {
            if let Some(texture) = index.and_then(|k| self.texture(k)) {
                m.set_shader_parameter(name, &texture.to_variant());
            }
        }
        m.set_shader_parameter("has_normal", &part.normal.is_some().to_variant());
        m
    }

    /// The arrays of a part, rounded where they stray by more than `error`.
    fn arrays(&self, part: &Part, error: Option<f32>) -> Rounded {
        let mut r = Rounded {
            positions: self.floats(part.positions),
            normals: self.floats(part.normals),
            uvs: self.floats(part.uvs),
            colors: self.slice(part.colors).chunks_exact(4).map(|c| [c[0], c[1], c[2], c[3]]).collect(),
            wind: self.slice(part.wind).chunks_exact(4).map(|c| [c[0], c[1], c[2], c[3]]).collect(),
            indices: self.slice(part.indices).chunks_exact(4).map(|c| u32::from_le_bytes([c[0], c[1], c[2], c[3]])).collect(),
        };
        if let Some(error) = error {
            r.round(error);
        }
        r
    }

    fn surface(&self, part: &Part, error: Option<f32>) -> VarArray {
        let r = self.arrays(part, error.filter(|_| !part.leaf));
        let vec3 = |v: &[[f32; 3]]| -> PackedVector3Array { v.iter().map(|[x, y, z]| Vector3::new(*x, *y, *z)).collect() };
        let uvs: PackedVector2Array = r.uvs.iter().map(|[u, v]| Vector2::new(*u, *v)).collect();
        let unit = |v: u8| f32::from(v) / 255.0;
        let colors: PackedColorArray = r.colors.iter().map(|c| Color::from_rgba(unit(c[0]), unit(c[1]), unit(c[2]), unit(c[3]))).collect();
        // Godot's front faces are clockwise, Arbrume's counter-clockwise.
        let indices: PackedInt32Array = r.indices.chunks_exact(3).flat_map(|t| [t[0], t[2], t[1]].map(u32::cast_signed)).collect();
        let mut arrays = VarArray::new();
        arrays.resize(ArrayType::MAX.ord() as usize, &Variant::nil());
        let mut put = |kind: ArrayType, value: Variant| arrays.set(kind.ord() as usize, &value);
        put(ArrayType::VERTEX, vec3(&r.positions).to_variant());
        put(ArrayType::NORMAL, vec3(&r.normals).to_variant());
        if !uvs.is_empty() {
            put(ArrayType::TEX_UV, uvs.to_variant());
        }
        put(ArrayType::COLOR, colors.to_variant());
        put(ArrayType::CUSTOM0, PackedByteArray::from(r.wind.as_flattened()).to_variant());
        put(ArrayType::INDEX, indices.to_variant());
        arrays
    }

    /// A level as a mesh, its bark rounded to within `error`.
    fn mesh(&mut self, level: &Level, error: Option<f32>, thing: bool) -> Gd<ArrayMesh> {
        let mut mesh = ArrayMesh::new_gd();
        let custom = (ArrayCustomFormat::RGBA8_UNORM.ord() as u64) << ArrayFormat::CUSTOM0_SHIFT.ord();
        for part in &level.parts {
            let arrays = self.surface(part, error);
            mesh.add_surface_from_arrays_ex(PrimitiveType::TRIANGLES, &arrays)
                .flags(ArrayFormat::from_ord(custom))
                .done();
            let material = self.material(part, thing);
            let last = mesh.get_surface_count() - 1;
            mesh.surface_set_material(last, &material.upcast::<Material>());
        }
        mesh
    }

    /// Every impostor atlas of a size in one array, in the order of the models.
    fn impostors(&self) -> Fallible<Option<Gd<ShaderMaterial>>> {
        let layers: Vec<_> = self.flora.models.iter().filter_map(|m| m.levels.last()?.impostor.as_ref()).collect();
        let Some(first) = layers.first() else { return Ok(None) };
        let mut material = ShaderMaterial::new_gd();
        material.set_shader(&load::<Shader>("res://shaders/impostor.gdshader"));
        material.set_shader_parameter("frames", &(first.frames as f32).to_variant());
        for (name, normal) in [("albedo_atlas", false), ("normal_atlas", true)] {
            let index = |i: &embrume_world::flora::Impostor| if normal { i.normal } else { i.albedo };
            let images: Array<Gd<Image>> =
                layers.iter().filter_map(|i| self.image(&self.flora.textures[index(i)])).collect();
            let mut array = Texture2DArray::new_gd();
            let error = array.create_from_images(&images);
            if error != godot::global::Error::OK {
                return Err(format!("impostor atlases: {error:?}").into());
            }
            material.set_shader_parameter(name, &array.to_variant());
        }
        Ok(Some(material))
    }
}

/// Place of a key among the trees, the small plants and the things.
fn index(key: &str) -> Option<usize> {
    let keys = PLANTS.iter().map(|p| p.key).chain(UNDERGROWTH.iter().map(|u| u.key)).chain(THINGS.iter().copied());
    keys.enumerate().find(|(_, k)| *k == key).map(|(n, _)| n)
}

impl Models {
    pub fn open(folder: &Path) -> Fallible<Self> {
        let flora: Flora = serde_json::from_slice(&std::fs::read(folder.join("flora.json"))?)?;
        let bytes = std::fs::read(folder.join("flora.bin"))?;
        let mut loader = Loader {
            textures: vec![None; flora.textures.len()],
            bark: load::<Shader>("res://shaders/bark.gdshader"),
            leaf: load::<Shader>("res://shaders/leaf.gdshader"),
            thing: load::<Shader>("res://shaders/thing.gdshader"),
            tuft: load::<Shader>("res://shaders/tuft.gdshader"),
            bytes,
            flora: flora.clone(),
        };
        let impostors = loader.impostors()?;
        let mut layer = -1.0;
        let mut shapes = Vec::new();
        let mut meshes = Vec::new();
        let mut casters = Vec::new();
        for m in &flora.models {
            let impostor = m.levels.last().and_then(|l| l.impostor.as_ref()).map(|i| {
                layer += 1.0;
                [layer, i.center[1], i.radius]
            });
            let thing = THINGS.contains(&m.key.as_str());
            // The numbers of the species change with the lists of the game; the keys do not.
            let species = index(&m.key).unwrap_or(m.species);
            shapes.push(Shape { species, height: m.height, trunk_radius: m.trunk_radius, half: m.crown_radius, impostor });
            casters.push(m.levels.iter().find(|l| l.caster).map(|l| loader.mesh(l, None, thing)));
            let drawn = m.levels.iter().filter(|l| l.impostor.is_none() && !l.caster).enumerate();
            meshes.push(drawn.map(|(k, l)| loader.mesh(l, ROUND.get(k).copied().filter(|_| !thing), thing)).collect());
        }
        Ok(Self { shapes, meshes, casters, impostors, flora })
    }
}
