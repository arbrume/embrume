shader_type spatial;
render_mode cull_disabled, shadows_disabled;
// Octahedral impostors of `arbrume_lod::impostor`: three frames blended by dithering.
#include "res://shaders/plant.gdshaderinc"

uniform sampler2DArray albedo_atlas : source_color, repeat_disable, filter_nearest_mipmap;
uniform sampler2DArray normal_atlas : repeat_disable, filter_linear_mipmap;
uniform float frames = 8.0;
// Distance at which the impostors take over from the meshes; follows the quality.
uniform float start = 75.0;

varying flat vec2 cell_a;
varying flat vec2 cell_b;
varying flat vec2 cell_c;
varying flat vec3 weights;
varying vec2 uv_a;
varying vec2 uv_b;
varying vec2 uv_c;
varying flat float layer;
varying flat float seed;
varying flat vec2 turn;
varying vec3 world;
varying flat float sunny;
varying flat vec3 foot;

vec2 grid_point(vec3 d) {
	d.y = max(d.y, 0.0);
	vec2 xz = d.xz / max(abs(d.x) + d.y + abs(d.z), 1e-6);
	return vec2(xz.x + xz.y, xz.x - xz.y);
}

vec3 direction(vec2 g) {
	float x = 0.5 * (g.x + g.y), z = 0.5 * (g.x - g.y);
	return normalize(vec3(x, max(1.0 - abs(x) - abs(z), 0.0), z));
}

vec2 frame_uv(vec2 cell, vec3 p, vec3 view, float radius) {
	vec3 d = direction(2.0 * cell / (frames - 1.0) - 1.0);
	vec3 right = cross(vec3(0.0, 1.0, 0.0), d);
	right = dot(right, right) < 1e-8 ? cross(vec3(0.0, 0.0, -1.0), d) : normalize(right);
	vec3 up = cross(d, right);
	vec3 q = p - view * (dot(p, d) / max(dot(view, d), 0.05));
	return vec2(dot(q, right), dot(q, up)) / radius;
}

void vertex() {
	layer = INSTANCE_CUSTOM.x;
	seed = INSTANCE_CUSTOM.w;
	float radius = INSTANCE_CUSTOM.z;
	foot = MODEL_MATRIX[3].xyz;
	float scale = length(MODEL_MATRIX[1].xyz);
	turn = vec2(MODEL_MATRIX[0].x, MODEL_MATRIX[2].x) / scale;
	mat3 rotation = mat3(MODEL_MATRIX) / scale;
	vec3 center = foot + vec3(0.0, INSTANCE_CUSTOM.y * scale, 0.0);
	vec3 eye = CAMERA_POSITION_WORLD;
	float away = distance(eye.xz, foot.xz);
	vec3 lower = vec3(0.0, sinking(foot.xz), 0.0);
	vec3 to_eye = normalize(eye + lower - center);
	vec3 right = cross(vec3(0.0, 1.0, 0.0), to_eye);
	right = dot(right, right) < 1e-8 ? vec3(1.0, 0.0, 0.0) : normalize(right);
	vec3 up = cross(to_eye, right);
	world = center + (VERTEX.x * right + VERTEX.y * up) * radius * scale;
	vec3 view = transpose(rotation) * to_eye;
	vec3 local = transpose(rotation) * (world - center) / scale;
	vec2 g = (grid_point(view) * 0.5 + 0.5) * (frames - 1.0);
	vec2 base = min(floor(g), vec2(frames - 2.0));
	vec2 f = g - base;
	cell_b = base + vec2(1.0, 0.0);
	cell_c = base + vec2(0.0, 1.0);
	if (f.x + f.y < 1.0) {
		cell_a = base;
		weights = vec3(1.0 - f.x - f.y, f.x, f.y);
	} else {
		cell_a = base + 1.0;
		weights = vec3(f.x + f.y - 1.0, 1.0 - f.y, 1.0 - f.x);
	}
	uv_a = frame_uv(cell_a, local, view, radius);
	uv_b = frame_uv(cell_b, local, view, radius);
	uv_c = frame_uv(cell_c, local, view, radius);
	sunny = cloud_light(center);
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(world - lower, 1.0);
	NORMAL = to_eye;
	VERTEX = (inverse(MODEL_MATRIX) * vec4(world, 1.0)).xyz;
	MODELVIEW_MATRIX[3].xyz -= VIEW_MATRIX[1].xyz * sinking(foot.xz);
	if (away < start * 0.9) {
		POSITION = vec4(2.0, 2.0, 2.0, 1.0);
	}
}

vec2 atlas_uv(vec2 cell, vec2 uv) {
	return (cell + clamp(vec2(uv.x * 0.5 + 0.5, 0.5 - uv.y * 0.5), vec2(0.004), vec2(0.996))) / frames;
}

void fragment() {
	float noise = moving_noise(FRAGCOORD.xy, frame);
	float away = distance(CAMERA_POSITION_WORLD.xz, foot.xz);
	if (smoothstep(start * 0.9, start, away) < noise) {
		discard;
	}
	// One frame per pixel, drawn by its weight: a third of the texture reads.
	float pick = hash12(FRAGCOORD.xy + seed * 71.0);
	vec2 cell = pick < weights.x ? cell_a : pick < weights.x + weights.y ? cell_b : cell_c;
	vec2 uv = pick < weights.x ? uv_a : pick < weights.x + weights.y ? uv_b : uv_c;
	if (max(abs(uv.x), abs(uv.y)) > 1.0) {
		discard;
	}
	vec3 at = vec3(atlas_uv(cell, uv), layer);
	vec2 dx = dFdx(uv_a) * 0.5 / frames, dy = dFdy(uv_a) * 0.5 / frames;
	vec4 texel = textureGrad(albedo_atlas, at, dx, dy);
	// Godot reads BC1 without its alpha: the empty texels come out black.
	if (max(texel.r, max(texel.g, texel.b)) < 0.002) {
		discard;
	}
	vec3 n = textureGrad(normal_atlas, at, dx, dy).xyz * 2.0 - 1.0;
	n = vec3(turn.x * n.x + turn.y * n.z, n.y, -turn.y * n.x + turn.x * n.z);
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	vec3 tint = mix(vec3(0.86, 0.94, 0.90), vec3(1.14, 1.05, 0.92), fract(seed * 7.3)) * mix(0.88, 1.12, seed);
	ALBEDO = texel.rgb * tint * (1.0 - 0.18 * wetness);
	ROUGHNESS = 0.8;
	SPECULAR = 0.0;
	// Crowns shade their own lower half, which the baked colour does not hold.
	AO = mix(0.35, 1.0, clamp((world.y - foot.y) / 12.0, 0.0, 1.0));
}

void light() {
	float n = dot(NORMAL, LIGHT);
	float through = LIGHT_IS_DIRECTIONAL ? sunny : 1.0;
	vec3 lit = ATTENUATION * LIGHT_COLOR / PI * through;
	DIFFUSE_LIGHT += lit * (clamp(n, 0.0, 1.0) * 0.8 + 0.12 + 0.18 * clamp(-n, 0.0, 1.0));
}
