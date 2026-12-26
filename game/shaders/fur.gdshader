// The coat of a deer. COLOR tells the regions (`tools/deer.py`): belly, neck, rump, bare skin;
// UV and UV2.x the place on the animal at rest.
shader_type spatial;
#include "res://shaders/land.gdshaderinc"

uniform vec3 coat : source_color = vec3(0.45, 0.28, 0.15);
uniform vec3 belly : source_color = vec3(0.7, 0.6, 0.45);
uniform vec3 neck : source_color = vec3(0.4, 0.28, 0.18);
uniform vec3 rump : source_color = vec3(0.8, 0.7, 0.5);
uniform vec3 legs : source_color = vec3(0.35, 0.25, 0.16);
// White spots of the summer coat of a fallow deer, 0 or 1.
uniform float spots = 0.0;

varying vec3 world;
varying float open_sky;
// How much of the sky the leaves above leave free, 1 in the cave.
varying float leaves;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	MODELVIEW_MATRIX[3].xyz -= VIEW_MATRIX[1].xyz * sinking(world.xz);
	float roof = textureLod(ground_map, on_map(world.xz), 0.0).b;
	open_sky = 0.15 + 0.85 * roof * roof;
	float day = daylight(world);
	leaves = mix(1.0, open_sky, min(2.0 * day, 1.0));
	open_sky *= day;
}

void fragment() {
	vec3 rest = vec3(UV2.x, UV.x, UV.y);
	// Hair lies backwards and down.
	vec2 lie = vec2(rest.z * 0.85 - rest.y * 0.5, rest.y * 0.85 + rest.z * 0.5 + abs(rest.x));
	float hair = value_noise(lie * vec2(55.0, 420.0)) * 0.6 + value_noise(lie * vec2(120.0, 900.0) + 7.0) * 0.4;
	float tuft = fractal(lie * vec2(14.0, 34.0));
	vec3 color = mix(coat, coat * vec3(0.62, 0.58, 0.55), smoothstep(1.05, 1.22, rest.y) * smoothstep(-0.55, -0.35, rest.z));
	color = mix(color, legs, smoothstep(0.72, 0.42, rest.y));
	color = mix(color, neck, COLOR.g * 0.9);
	color = mix(color, belly, COLOR.r * 0.9);
	vec2 grid = lie * vec2(11.0, 13.0);
	vec2 cell = floor(grid);
	float spot = smoothstep(0.24, 0.13, length(fract(grid) - 0.3 - 0.4 * vec2(hash12(cell), hash12(cell + 5.0))));
	color = mix(color, vec3(0.86, 0.80, 0.68), spot * spots * smoothstep(0.75, 0.9, rest.y) * (1.0 - COLOR.g) * (1.0 - COLOR.r));
	color = mix(color, rump, COLOR.b);
	color *= mix(0.72, 1.18, hair) * mix(0.86, 1.1, tuft);
	color = mix(color, vec3(0.05, 0.045, 0.04), COLOR.a);
	ALBEDO = color * (1.0 - 0.35 * wetness) * under_leaves(leaves);
	ROUGHNESS = mix(0.85, 0.25, COLOR.a);
	SPECULAR = mix(0.12, 0.5, COLOR.a) * open_sky;
	AO = open_sky;
	AO_LIGHT_AFFECT = 0.0;
	// Light that shines through the ends of the hair.
	RIM = 0.25 * (1.0 - COLOR.a) * open_sky;
	RIM_TINT = 0.7;
}
