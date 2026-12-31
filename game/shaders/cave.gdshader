// The rock of the cave. About the mouth it is that of `terrain.gdshader`, laid the same way.
shader_type spatial;
render_mode cull_back, diffuse_burley;
#include "res://shaders/land.gdshaderinc"
#include "res://shaders/covers.gdshaderinc"

// A boulder that lies on the ground of the hill.
uniform bool loose = false;

varying vec3 world;
varying vec3 facing;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	facing = NORMAL;
	MODELVIEW_MATRIX[3].xyz -= VIEW_MATRIX[1].xyz * sinking(world.xz);
}

void fragment() {
	float open = min(COLOR.r, daylight(world));
	// What stands out over the ground of the hill is not there.
	if (!loose && open > 0.02 && world.y > land_height(world.xz) + 0.04) {
		discard;
	}
	float away = distance(CAMERA_POSITION_WORLD, world);
	vec3 n = normalize(facing);
	float broad = fractal(world.xz / 37.0), fine = fractal(world.xz / 6.3 + 40.0);
	int rock = fractal(world.xz / 900.0) > 0.5 ? GREY_ROCK : CLIFF;
	// One picture for each side the walls look to, half and half on the edges.
	float east = smoothstep(-0.15, 0.15, abs(n.x) - abs(n.z));
	Surface s;
	vec3 t, b;
	if (east < 1.0) {
		s = read_layer(rock, world.xy, away);
	}
	if (east > 0.0) {
		Surface other = read_layer(rock, world.zy, away);
		s = east < 1.0 ? over(s, other, east) : other;
	}
	// Laid from above where the rock is nearly flat, or the picture is drawn out.
	float flat_rock = smoothstep(0.62, 0.80, n.y);
	if (flat_rock > 0.0) {
		s = over(s, read_layer(rock, world.xz, away), flat_rock);
	}
	float strata = value_noise(vec2(world.y * 0.45 + broad * 3.0, 3.0));
	s.color *= mix(0.72, 1.12, strata);
	float roof = smoothstep(0.55, 0.85, -n.y);
	if (roof > 0.0) {
		s = over(s, read_layer(rock, world.xz * 0.9 + 3.7, away), roof);
	}
	// Broken stone and dirt on the floor.
	float level = smoothstep(0.62, 0.86, n.y + 0.25 * (fine - 0.5));
	if (loose) {
		s.color = mix(s.color * mix(0.62, 0.9, broad), vec3(0.09, 0.11, 0.045), level * smoothstep(0.35, 0.65, fine) * 0.75);
		level = 0.0;
	}
	if (level > 0.0) {
		Surface dirt = read_layer(MUD, world.xz, away);
		dirt.color = mix(dirt.color, vec3(dot(dirt.color, vec3(0.33))), 0.55) * 0.75;
		dirt = over(dirt, read_layer(SCREE, world.xz, away), smoothstep(0.35, 0.62, fractal(world.xz / 3.1 + 9.0)));
		s = over(s, dirt, level);
	}
	// Water that seeps: dark runs on the walls, wet patches below.
	float runs = smoothstep(0.55, 0.75, value_noise(vec2((world.x + world.z) * 0.9, world.y * 0.10)) * 0.7 + 0.3 * fine);
	float damp = max(runs * (1.0 - level), level * smoothstep(0.60, 0.72, fractal(world.xz / 4.3 + 77.0)));
	damp = max(damp, wetness * 0.7 * smoothstep(0.35, 0.8, open));
	vec3 side = normalize(abs(n.y) < 0.99 ? cross(vec3(0.0, 1.0, 0.0), n) : vec3(1.0, 0.0, 0.0));
	vec3 rise = cross(n, side);
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(n + (side * s.normal.x + rise * s.normal.y) * 0.8), 0.0)).xyz);
	float shade = mix(0.35, 1.0, COLOR.g);
	ALBEDO = s.color * mix(0.7, 1.0, shade) * (1.0 - 0.42 * damp);
	ROUGHNESS = mix(s.rough, 0.30, damp * 0.75);
	SPECULAR = mix(0.12, 0.45, damp) * min(open * 2.0, 1.0);
	AO = s.ao * shade * open;
	AO_LIGHT_AFFECT = 0.0;
}

void light() {
	float through = LIGHT_IS_DIRECTIONAL ? cloud_light(world) * smoothstep(0.01, 0.08, daylight(world)) : 1.0;
	vec3 lit = ATTENUATION * LIGHT_COLOR / PI * through * clamp(dot(NORMAL, LIGHT), 0.0, 1.0);
	DIFFUSE_LIGHT += lit;
	float gloss = exp2(10.0 * (1.0 - ROUGHNESS));
	SPECULAR_LIGHT += lit * 0.03 * (gloss + 8.0) * 0.125 * pow(clamp(dot(NORMAL, normalize(LIGHT + VIEW)), 0.0, 1.0), gloss);
}
