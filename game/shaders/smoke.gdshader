// The smoke of a crater: puffs that rise from vents within its rim, swell and drift with the wind.
shader_type spatial;
render_mode skip_vertex_transform, cull_disabled, depth_draw_never, shadows_disabled, diffuse_burley, specular_disabled;
#include "res://shaders/land.gdshaderinc"

uniform int puffs = 72;
// Seconds from the vent to nothing, and the height reached by then, in meters.
const float LIFE = 75.0;
const float RISE = 620.0;

varying float age;
varying float dice;
varying float thick;

void vertex() {
	float k = float(INSTANCE_ID);
	float turns = clock / LIFE + k / float(puffs);
	age = fract(turns);
	dice = hash12(vec2(k, floor(turns)));
	float around = 6.2832 * hash12(vec2(k + 0.5, floor(turns)));
	// Three vents at the inner foot of the rim.
	float vent = 2.1 * floor(dice * 3.0) + 0.6;
	vec3 at = vec3(cos(vent), 0.0, sin(vent)) * 48.0 + vec3(0.0, 20.0, 0.0);
	float up = pow(age, 0.75);
	at.y += RISE * up / (1.0 + 0.05 * wind.z);
	at.xz += wind.xy * wind.z * LIFE * 0.55 * age * age + vec2(cos(around), sin(around)) * 26.0 * age;
	float wide = mix(14.0, 190.0, pow(age, 0.8)) * mix(0.8, 1.25, dice);
	vec3 foot = MODEL_MATRIX[3].xyz;
	vec3 to = CAMERA_POSITION_WORLD - (foot + at);
	vec3 side = normalize(cross(vec3(0.0, 1.0, 0.0), to));
	vec3 over = normalize(cross(to, side));
	float spin = around + (dice - 0.5) * 2.0 * age;
	vec2 q = mat2(vec2(cos(spin), sin(spin)), vec2(-sin(spin), cos(spin))) * (UV - 0.5) * wide;
	vec3 world = foot + at + side * q.x + over * q.y;
	thick = smoothstep(0.0, 0.05, age) * pow(1.0 - age, 1.3) * 0.75 * smoothstep(4.0, 60.0, length(to));
	VERTEX = (VIEW_MATRIX * vec4(sunk(world), 1.0)).xyz;
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(vec3(0.0, 0.7, 0.0) + normalize(to) * 0.5), 0.0)).xyz);
}

void fragment() {
	vec2 q = UV - 0.5;
	float lumps = fractal(UV * 3.0 + dice * 37.0) * 0.7 + fractal(UV * 8.0 + dice * 91.0) * 0.3;
	float body = smoothstep(0.5, 0.12, length(q) + 0.36 * (lumps - 0.5));
	ALBEDO = mix(vec3(0.16, 0.15, 0.145), vec3(0.46), smoothstep(0.0, 0.5, age)) * mix(0.75, 1.1, lumps);
	ALPHA = body * thick;
	ROUGHNESS = 1.0;
}

void light() {
	DIFFUSE_LIGHT += ATTENUATION * LIGHT_COLOR / PI * (0.45 + 0.55 * clamp(dot(NORMAL, LIGHT), 0.0, 1.0));
}
