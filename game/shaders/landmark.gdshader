// The rocks and the giant stump that mark places from afar, in the textures of the ground.
shader_type spatial;
render_mode cull_back, diffuse_burley;
#include "res://shaders/land.gdshaderinc"

uniform sampler2DArray ground_a : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2DArray ground_b : repeat_enable, filter_linear_mipmap_anisotropic;
uniform float tile_size[16];
// 0 for rock, 1 for old wood.
uniform int stuff = 0;

// Layers of `tools/ground.py`.
const int MOSS = 7, CLIFF = 10;

varying vec3 world;
varying vec3 out_way;
varying vec3 own;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	out_way = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	// The patterns are written for the shapes of `landmark.rs` before they are scaled.
	own = VERTEX / 1.8;
	MODELVIEW_MATRIX[3].xyz -= VIEW_MATRIX[1].xyz * sinking(world.xz);
}

vec4 from_sides(sampler2DArray maps, int layer, vec3 at, vec3 share) {
	return texture(maps, vec3(at.zy, float(layer))) * share.x + texture(maps, vec3(at.xz, float(layer))) * share.y
			+ texture(maps, vec3(at.xy, float(layer))) * share.z;
}

void fragment() {
	float away = distance(CAMERA_POSITION_WORLD, world);
	vec3 n = normalize(out_way);
	vec3 share = pow(abs(n), vec3(4.0));
	share /= share.x + share.y + share.z;
	vec3 color;
	float rough, hollow;
	if (stuff == 0) {
		vec3 at = world / tile_size[CLIFF];
		vec4 a = from_sides(ground_a, CLIFF, at, share);
		vec4 wide = from_sides(ground_a, CLIFF, at * 0.137, share);
		vec4 b = from_sides(ground_b, CLIFF, at, share);
		color = mix(a.rgb, wide.rgb, 0.25 + 0.45 * smoothstep(15.0, 120.0, away));
		color *= mix(vec3(0.82, 0.86, 0.92), vec3(1.1, 1.0, 0.88), smoothstep(0.3, 0.7, fractal(world.xz / 60.0 + world.y / 90.0)));
		// Beds of the rock, and dark streaks where water runs down.
		color *= mix(0.68, 1.15, value_noise(vec2(own.y * 0.45 + 0.054 * own.x + value_noise(world.xz / 14.0), 3.0)));
		color *= mix(1.0, 0.66, smoothstep(0.55, 0.8, fractal(vec2((own.x + own.z) / 2.6, own.y / 40.0))) * (1.0 - share.y));
		rough = b.b;
		hollow = b.a;
		n = normalize(n + (1.0 - smoothstep(20.0, 160.0, away)) * 0.5 * vec3(b.x - 0.5, 0.0, b.y - 0.5));
	} else {
		float turn = atan(own.z, own.x) * 12.0;
		float r = length(own.xz);
		float grain = fractal(vec2(turn * 1.7, own.y / 7.0));
		float fine = fractal(vec2(turn * 9.0, own.y / 2.2));
		color = mix(vec3(0.045, 0.034, 0.026), vec3(0.19, 0.155, 0.12), smoothstep(0.25, 0.75, 0.6 * grain + 0.4 * fine));
		// Weathered silver where the bark is gone, char within.
		color = mix(color, vec3(0.27, 0.25, 0.225) * mix(0.6, 1.1, fine), smoothstep(0.50, 0.62, fractal(vec2(turn / 5.0, own.y / 24.0) + 9.0)) * 0.8);
		color = mix(color, vec3(0.022, 0.019, 0.017), smoothstep(9.6, 8.4, r) * smoothstep(12.0, 18.0, own.y));
		color *= 0.6;
		rough = 0.95;
		hollow = mix(0.55, 1.0, smoothstep(0.3, 0.6, grain));
		n = normalize(n + (1.0 - smoothstep(20.0, 200.0, away)) * (fine - 0.5) * vec3(-own.z, 0.0, own.x) / max(r, 1.0));
	}
	// Moss and grass on the ledges.
	float moist = texture(ground_map, on_map(world.xz)).g;
	float ledge = smoothstep(0.45, 0.78, n.y + 0.35 * (fractal(world.xz / 2.7 + world.y / 5.0) - 0.5)) * smoothstep(0.1, 0.45, moist);
	color = mix(color, texture(ground_a, vec3(world.xz / tile_size[MOSS], float(MOSS))).rgb * vec3(0.75, 0.9, 0.55), 0.85 * ledge);
	ALBEDO = color * (1.0 - 0.4 * wetness);
	ROUGHNESS = mix(rough, 0.45, 0.6 * wetness);
	AO = hollow * mix(0.55, 1.0, smoothstep(-1.0, 5.0, own.y));
	AO_LIGHT_AFFECT = 0.2;
	SPECULAR = 0.25;
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
}

void light() {
	vec3 lit = ATTENUATION * LIGHT_COLOR / PI * (LIGHT_IS_DIRECTIONAL ? cloud_light(world) : 1.0);
	DIFFUSE_LIGHT += lit * clamp(dot(NORMAL, LIGHT), 0.0, 1.0);
	float gloss = exp2(8.0 * (1.0 - ROUGHNESS));
	float facing = clamp(dot(NORMAL, normalize(LIGHT + VIEW)), 0.0, 1.0);
	SPECULAR_LIGHT += lit * 0.03 * (gloss + 8.0) * 0.125 * pow(facing, gloss) * step(0.0, dot(NORMAL, LIGHT));
}
