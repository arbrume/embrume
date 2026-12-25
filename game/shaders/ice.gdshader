// What floats before the shelves: floes, whose points know their plate, and icebergs.
shader_type spatial;
render_mode cull_back, diffuse_burley;
#include "res://shaders/land.gdshaderinc"
#include "res://shaders/ice.gdshaderinc"

const int WAVES = 60;
uniform vec4 waves[WAVES];
uniform sampler2D canopy_map : filter_linear, repeat_enable;
// Floes ride the waves; icebergs are too heavy.
uniform bool floes = true;

varying vec3 world;
varying vec3 out_way;
varying float tint;

// `Sea::heave`.
float heave(vec2 at, float radius) {
	float ice = textureLod(canopy_map, on_map(at), 0.0).a * 1.275;
	float depth = max(-land_height_fast(at), 0.0) * (1.0 - 0.998 * smoothstep(0.15, 0.7, ice));
	float up = 0.0;
	for (int i = 0; i < WAVES; i++) {
		vec4 w = waves[i];
		float k = length(w.xy);
		if (k * radius < 2.2) {
			up += w.z * tanh(k * depth * 1.6) * smoothstep(2.2, 0.6, k * radius) * cos(dot(w.xy, at) + w.w);
		}
	}
	return up;
}

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	out_way = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	tint = 0.5;
	if (floes) {
		vec2 middle = MODEL_MATRIX[3].xz + CUSTOM0.xy;
		tint = fract(CUSTOM0.z * 17.0);
		if (distance(CAMERA_POSITION_WORLD.xz, middle) < 900.0) {
			world.y += heave(middle, CUSTOM0.z);
		}
		VERTEX.y = world.y;
	} else {
		// The shapes are stretched, so the normal is that of the stretched face.
		vec3 wide = vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
		out_way = normalize((MODEL_MATRIX * vec4(NORMAL / (wide * wide), 0.0)).xyz);
	}
	MODELVIEW_MATRIX[3].xyz -= VIEW_MATRIX[1].xyz * sinking(world.xz);
}

void fragment() {
	float away = distance(CAMERA_POSITION_WORLD, world);
	vec3 n = normalize(out_way);
	float near = exp(-away / 120.0);
	// Drifts that the wind has cut into the snow.
	vec2 g = vec2(0.35, 0.0);
	vec2 at = world.xz * vec2(0.55, 1.3);
	float h = fractal(at);
	n = normalize(n - 0.5 * near * vec3(fractal(at + g.xy) - h, 0.0, fractal(at + g.yx) - h));
	float snow = smoothstep(0.55, 0.80, n.y + 0.12 * (fractal(world.xz / 3.0) - 0.5));
	vec3 white = vec3(0.50, 0.54, 0.59) * mix(0.78, 1.06, fractal(world.xz / 7.0)) * mix(0.82, 1.0, tint);
	vec3 bare = floes ? mix(vec3(0.10, 0.34, 0.40), vec3(0.40, 0.55, 0.60), smoothstep(-0.35, 0.35, world.y)) : bare_ice(world, n);
	ALBEDO = mix(bare, white, snow);
	ROUGHNESS = mix(0.38, 0.85, snow);
	SPECULAR = mix(0.4, 0.2, snow);
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	// Light that entered elsewhere leaves through the bare ice.
	EMISSION = bare * bare * (1.0 - snow) * 0.12 * smoothstep(-0.05, 0.3, sun.y);
}

void light() {
	vec3 lit = ATTENUATION * LIGHT_COLOR / PI * (LIGHT_IS_DIRECTIONAL ? cloud_light(world) : 1.0);
	DIFFUSE_LIGHT += lit * clamp(dot(NORMAL, LIGHT) * 0.85 + 0.15, 0.0, 1.0);
	float gloss = exp2(9.0 * (1.0 - ROUGHNESS));
	float facing = clamp(dot(NORMAL, normalize(LIGHT + VIEW)), 0.0, 1.0);
	SPECULAR_LIGHT += lit * 0.03 * (gloss + 8.0) * 0.125 * pow(facing, gloss) * step(0.0, dot(NORMAL, LIGHT));
}
