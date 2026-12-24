//! The plants the game draws: Arbrume variants of every species, with their levels of
//! detail, packed in one file (`docs/data.md`).
use std::collections::HashMap;
use std::error::Error;
use std::fs;
use std::io::Write;
use std::path::Path;

use arbrume_core::mesh::{Material, MeshBuffers, MeshPart, PartKind};
use arbrume_forest::{SpeciesVariants, Variant};
use arbrume_texture::Image;
use arbrume_texture::mips::{MipAlpha, MipLevel, mip_chain};
use arbrume_gen::LodMesh;
use rayon::prelude::*;

use crate::floor::Made;
use serde::{Deserialize, Serialize};
use texpresso::{Format, Params};

/// Where the bytes of an array are in `flora.bin`.
#[derive(Debug, Clone, Copy, Serialize, Deserialize)]
pub struct Span {
    pub at: u64,
    pub bytes: u64,
}

/// A block-compressed texture with all its levels.
#[derive(Debug, Clone, Copy, Serialize, Deserialize)]
pub struct Texture {
    pub width: u32,
    pub height: u32,
    /// BC1 with one bit of alpha; BC3 otherwise.
    pub one_bit: bool,
    pub span: Span,
}

/// One drawable part. Positions and normals are `[f32; 3]`, texture coordinates
/// `[f32; 2]`, colours and wind `[u8; 4]`, indices `u32`.
#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct Part {
    pub leaf: bool,
    pub vertices: usize,
    pub positions: Span,
    pub normals: Span,
    pub uvs: Span,
    pub colors: Span,
    /// Place along the trunk, place along the branch, flutter, phase of the branch.
    pub wind: Span,
    pub indices: Span,
    pub base_color: [f32; 4],
    pub roughness: f32,
    pub cutoff: Option<f32>,
    /// Index of the textures in [`Flora::textures`].
    pub albedo: Option<usize>,
    pub normal: Option<usize>,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct Impostor {
    pub frames: u32,
    pub frame_size: u32,
    pub center: [f32; 3],
    pub radius: f32,
    pub albedo: usize,
    pub normal: usize,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct Level {
    pub parts: Vec<Part>,
    pub impostor: Option<Impostor>,
    pub triangles: usize,
    /// Too coarse to be seen: it only casts the shadow of the plant.
    #[serde(default)]
    pub caster: bool,
    /// Height on screen, in pixels, up to which the level is meant.
    pub pixels: f32,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct Model {
    /// Index of the species in the world; the undergrowth, then the things, are numbered after the trees.
    pub species: usize,
    pub key: String,
    pub height: f32,
    pub trunk_radius: f32,
    /// Radius of the crown; half the longest side of a rock, a stump or a fallen trunk.
    pub crown_radius: f32,
    /// Mean linear colour of the foliage.
    pub color: [f32; 3],
    pub levels: Vec<Level>,
}

/// `flora.json`.
#[derive(Debug, Clone, Default, Serialize, Deserialize)]
pub struct Flora {
    pub textures: Vec<Texture>,
    pub models: Vec<Model>,
}

/// A compressed texture: its size, format and blocks.
struct Packed {
    width: u32,
    height: u32,
    one_bit: bool,
    bytes: Vec<u8>,
}

#[derive(Clone, Copy, PartialEq, Eq, Hash)]
enum Use {
    /// Alpha-tested or opaque colour, at a cutoff in 1/255.
    Color(u8),
    /// Impostor atlas with frames of this size, dithered.
    Atlas(u32),
    /// Normals, whose alpha may hold a height.
    Normal,
    /// The same for an impostor, at half the size of its colours.
    AtlasNormal,
}

fn mips(image: &Image, usage: Use) -> Result<Vec<MipLevel>, String> {
    match usage {
        Use::Color(cutoff) => mip_chain(image, MipAlpha::Coverage, f32::from(cutoff) / 255.0),
        Use::Atlas(tile) => mip_chain(image, MipAlpha::Dither { tile }, 0.5),
        Use::Normal => Ok(plain_mips(image)),
        Use::AtlasNormal => Ok(plain_mips(image).split_off(1)),
    }
}

/// Mipmaps of data that is not a colour: the mean of each block.
fn plain_mips(image: &Image) -> Vec<MipLevel> {
    let mut levels = vec![MipLevel { width: image.width, height: image.height, rgba: image.data.clone() }];
    while let Some(last) = levels.last().filter(|l| l.width > 1 || l.height > 1) {
        let (w, h) = ((last.width / 2).max(1), (last.height / 2).max(1));
        let at = |x: u32, y: u32, c: usize| {
            u32::from(last.rgba[4 * (y.min(last.height - 1) * last.width + x.min(last.width - 1)) as usize + c])
        };
        let mut rgba = Vec::with_capacity(4 * (w * h) as usize);
        for y in 0..h {
            for x in 0..w {
                rgba.extend((0..4).map(|c| {
                    let sum = at(2 * x, 2 * y, c) + at(2 * x + 1, 2 * y, c) + at(2 * x, 2 * y + 1, c) + at(2 * x + 1, 2 * y + 1, c);
                    ((sum + 2) / 4) as u8
                }));
            }
        }
        levels.push(MipLevel { width: w, height: h, rgba });
    }
    levels
}

/// Four channels, whatever the image holds.
fn rgba(image: Image) -> Image {
    let n = usize::from(image.channels);
    if n == 4 {
        return image;
    }
    let data = image
        .data
        .chunks_exact(n)
        .flat_map(|p| if n < 3 { [p[0], p[0], p[0], 255] } else { [p[0], p[1], p[2], 255] })
        .collect();
    Image { channels: 4, data, ..image }
}

fn compress(png: &[u8], usage: Use) -> Result<Packed, String> {
    let image = rgba(arbrume_texture::decode_image(png)?);
    let mut bytes = Vec::new();
    // The coverage of an atlas is dithered: one bit of alpha holds it.
    let format = if matches!(usage, Use::Atlas(_)) { Format::Bc1 } else { Format::Bc3 };
    let levels = mips(&image, usage)?;
    let (width, height) = (levels[0].width, levels[0].height);
    for level in levels {
        let (w, h) = (level.width as usize, level.height as usize);
        let start = bytes.len();
        bytes.resize(start + format.compressed_size(w, h), 0);
        let params = Params { algorithm: texpresso::Algorithm::RangeFit, ..Params::default() };
        format.compress(&level.rgba, w, h, params, &mut bytes[start..]);
    }
    Ok(Packed { width, height, one_bit: format == Format::Bc1, bytes })
}

/// Writes `flora.bin` and gathers `flora.json`.
pub struct Packer {
    file: std::io::BufWriter<fs::File>,
    at: u64,
    flora: Flora,
    known: HashMap<(Use, Vec<u8>), usize>,
}

impl Packer {
    pub fn new(out: &Path) -> std::io::Result<Self> {
        fs::create_dir_all(out)?;
        let file = std::io::BufWriter::new(fs::File::create(out.join("flora.bin"))?);
        Ok(Self { file, at: 0, flora: Flora::default(), known: HashMap::new() })
    }

    fn put(&mut self, bytes: &[u8]) -> std::io::Result<Span> {
        self.file.write_all(bytes)?;
        let span = Span { at: self.at, bytes: bytes.len() as u64 };
        self.at += span.bytes;
        Ok(span)
    }

    /// Compresses the new textures among `wanted`, in parallel.
    fn textures(&mut self, wanted: Vec<(Use, Vec<u8>)>) -> Result<(), Box<dyn Error>> {
        let mut fresh: Vec<(Use, Vec<u8>)> = Vec::new();
        for w in wanted {
            if !self.known.contains_key(&w) && !fresh.contains(&w) {
                fresh.push(w);
            }
        }
        let packed: Vec<Packed> = fresh.par_iter().map(|(u, png)| compress(png, *u)).collect::<Result<_, _>>()?;
        for (key, p) in fresh.into_iter().zip(packed) {
            let span = self.put(&p.bytes)?;
            self.known.insert(key, self.flora.textures.len());
            self.flora.textures.push(Texture { width: p.width, height: p.height, one_bit: p.one_bit, span });
        }
        Ok(())
    }

    fn part(&mut self, part: &MeshPart) -> std::io::Result<Part> {
        let b = &part.buffers;
        let texture = |key: Option<(Use, Vec<u8>)>| key.and_then(|k| self.known.get(&k).copied());
        let (albedo, normal) = (texture(color_key(&part.material)), texture(normal_key(&part.material)));
        Ok(Part {
            leaf: part.kind == PartKind::Leaf,
            vertices: b.positions.len(),
            positions: self.put(bytemuck::cast_slice(&b.positions))?,
            normals: self.put(bytemuck::cast_slice(&b.normals))?,
            uvs: self.put(bytemuck::cast_slice(&b.uvs))?,
            colors: self.put(bytemuck::cast_slice(&colors(b)))?,
            wind: self.put(bytemuck::cast_slice(&wind(b)))?,
            indices: self.put(bytemuck::cast_slice(&b.indices))?,
            base_color: part.material.base_color,
            roughness: part.material.roughness,
            cutoff: part.material.alpha_cutoff,
            albedo,
            normal,
        })
    }

    fn level(&mut self, level: &LodMesh) -> Result<Level, Box<dyn Error>> {
        let impostor = match (&level.impostor, level.mesh.parts.first()) {
            (Some(layout), Some(part)) => {
                let png = |p: &Option<Vec<u8>>| p.clone().ok_or("an impostor without its atlas");
                let keys = [
                    (Use::Atlas(layout.frame_size), png(&part.material.base_color_texture)?),
                    (Use::AtlasNormal, png(&part.material.normal_texture)?),
                ];
                self.textures(keys.to_vec())?;
                Some(Impostor {
                    frames: layout.frames,
                    frame_size: layout.frame_size,
                    center: layout.center,
                    radius: layout.radius,
                    albedo: self.known[&keys[0]],
                    normal: self.known[&keys[1]],
                })
            }
            _ => None,
        };
        let mut parts = Vec::new();
        if impostor.is_none() {
            for part in level.mesh.parts.iter().filter(|p| !p.buffers.indices.is_empty()) {
                let keys = color_key(&part.material).into_iter().chain(normal_key(&part.material));
                self.textures(keys.collect())?;
                parts.push(self.part(part)?);
            }
        }
        Ok(Level { parts, impostor, triangles: level.triangles, caster: false, pixels: level.max_screen_height })
    }

    fn variant(&mut self, species: usize, key: &str, variant: &Variant) -> Result<(), Box<dyn Error>> {
        let drawn: Vec<&LodMesh> = kept(&variant.levels, variant.height).collect();
        let mut levels = Vec::new();
        if let Some(l) = caster(&variant.levels, &drawn) {
            levels.push(Level { caster: true, ..self.level(l)? });
        }
        for l in drawn {
            levels.push(self.level(l)?);
        }
        self.flora.models.push(Model {
            species,
            key: key.to_owned(),
            height: variant.height,
            trunk_radius: crate::species::trunk(key, variant.trunk_radius),
            crown_radius: variant.crown_radius,
            color: foliage(variant),
            levels,
        });
        Ok(())
    }

    /// Adds every variant of `grown` under the species `species`.
    pub fn add(&mut self, species: usize, key: &str, grown: &SpeciesVariants) -> Result<(), Box<dyn Error>> {
        grown.variants.iter().try_for_each(|v| self.variant(species, key, v))
    }

    /// Adds a thing that is no plant, all its levels drawn.
    pub fn thing(&mut self, species: usize, made: &Made) -> Result<(), Box<dyn Error>> {
        let levels = made.levels.iter().map(|l| self.level(l)).collect::<Result<_, _>>()?;
        self.flora.models.push(Model {
            species,
            key: made.key.to_owned(),
            height: made.height,
            trunk_radius: made.radius,
            crown_radius: made.half,
            color: [0.1; 3],
            levels,
        });
        Ok(())
    }

    pub fn finish(mut self, out: &Path) -> Result<Flora, Box<dyn Error>> {
        self.file.flush()?;
        fs::write(out.join("flora.json"), serde_json::to_vec(&self.flora)?)?;
        Ok(self.flora)
    }
}

/// Most triangles of the finest level: some tens of trees are drawn with it.
const FINEST: usize = 220_000;
/// Mesh levels of a model.
const MESHES: usize = 3;

/// Share of the triangles of the grown plant under which a tree loses its look: the few
/// leaves left are drawn huge to keep the crown full.
const COARSEST: f32 = 0.035;
/// Triangles that are enough for any tree from afar.
const AMPLE: f32 = 9000.0;
/// Fewest triangles of a tree.
const FEWEST: usize = 700;
/// Fewest triangles of the mesh that casts the shadow of a tree.
const CASTER: usize = 250;

/// The levels the game draws: the first meshes under [`FINEST`], then the impostor.
fn kept(levels: &[LodMesh], height: f32) -> impl Iterator<Item = &LodMesh> {
    let full = levels.first().map_or(0, |l| l.triangles) as f32;
    let fair = move |l: &&LodMesh| height < 1.6 || (l.triangles >= FEWEST && l.triangles as f32 >= (COARSEST * full).min(AMPLE));
    let meshes = levels.iter().filter(|l| l.impostor.is_none());
    let light = meshes.filter(|l| l.triangles <= FINEST).enumerate().filter(move |(k, l)| *k == 0 || fair(l));
    let mut above = usize::MAX;
    let light = light.map(|(_, l)| l).filter(move |l| std::mem::replace(&mut above, l.triangles) > l.triangles).take(MESHES);
    light.chain(levels.iter().filter(|l| l.impostor.is_some()))
}

/// Top and radius of a mesh.
fn extent(level: &LodMesh) -> [f32; 2] {
    let points = level.mesh.parts.iter().flat_map(|p| &p.buffers.positions);
    points.fold([0.0; 2], |[top, radius], p| [top.max(p[1]), radius.max(p[0].hypot(p[2]))])
}

/// Whether a level keeps the shape of the finest: the few large leaves of the coarsest
/// ones reach out of the crown, and so would their shadow.
fn in_shape(level: &LodMesh, finest: Option<[f32; 2]>) -> bool {
    let [top, radius] = extent(level);
    finest.is_none_or(|f| top <= 1.15 * f[0] && radius <= 1.35 * f[1])
}

/// The lightest mesh good enough for the shadow, when it is not drawn itself.
fn caster<'a>(levels: &'a [LodMesh], kept: &[&LodMesh]) -> Option<&'a LodMesh> {
    let finest = levels.first().map(extent);
    let meshes = levels.iter().filter(|l| l.impostor.is_none() && l.triangles >= CASTER && in_shape(l, finest));
    let drawn = kept.iter().filter(|l| l.impostor.is_none()).map(|l| l.triangles).min()?;
    meshes.min_by_key(|l| l.triangles).filter(|l| l.triangles < drawn)
}

fn color_key(m: &Material) -> Option<(Use, Vec<u8>)> {
    let cutoff = (m.alpha_cutoff.unwrap_or(0.0) * 255.0) as u8;
    m.base_color_texture.clone().map(|t| (Use::Color(cutoff), t))
}

fn normal_key(m: &Material) -> Option<(Use, Vec<u8>)> {
    m.normal_texture.clone().map(|t| (Use::Normal, t))
}

fn colors(b: &MeshBuffers) -> Vec<[u8; 4]> {
    if b.colors.is_empty() {
        return vec![[255; 4]; b.positions.len()];
    }
    b.colors.iter().map(|c| c.map(|v| (v.clamp(0.0, 1.0) * 255.0 + 0.5) as u8)).collect()
}

fn wind(b: &MeshBuffers) -> Vec<[u8; 4]> {
    if b.wind.is_empty() {
        return vec![[0; 4]; b.positions.len()];
    }
    let unit = |v: f32| (v.clamp(0.0, 1.0) * 255.0 + 0.5) as u8;
    let phase = |branch: f32| (branch * 0.618_034).fract();
    b.wind.iter().map(|w| [unit(w[0]), unit(w[1].max(w[2])), unit(w[5]), unit(phase(w[4]))]).collect()
}

/// Mean colour of the texels an impostor shows, which is what a far crown looks like.
fn foliage(variant: &Variant) -> [f32; 3] {
    let png = variant.levels.last().and_then(|l| l.mesh.parts.first()).and_then(|p| p.material.base_color_texture.as_ref());
    let Some(image) = png.and_then(|p| arbrume_texture::decode_image(p).ok()).map(rgba) else {
        return [0.08, 0.12, 0.04];
    };
    let mut sum = [0.0_f32; 4];
    for p in image.data.chunks_exact(4).filter(|p| p[3] > 127) {
        (0..3).for_each(|c| sum[c] += (f32::from(p[c]) / 255.0).powf(2.2));
        sum[3] += 1.0;
    }
    [0, 1, 2].map(|c| sum[c] / sum[3].max(1.0))
}
