shader_type spatial;
render_mode cull_disabled;
// A square of tufts about the camera. Each cell of the ground keeps its own tuft, so the
// field stands still while the square moves.
#include "res://shaders/plant.gdshaderinc"

uniform int side = 160;
uniform float spacing = 0.25;
// Distances where the field starts and ends.
uniform vec2 reach = vec2(0.0, 20.0);

varying vec3 world;
varying vec3 tint;
varying flat float sunny;
varying float up_blade;
varying flat float open_sky;

void vertex() {
	vec2 center = floor(CAMERA_POSITION_WORLD.xz / spacing);
	vec2 own = center + vec2(float(INSTANCE_ID % side), float(INSTANCE_ID / side)) - float(side / 2);
	vec2 dice = vec2(hash12(own + 0.5), hash12(own + 91.7));
	vec2 xz = (own + dice) * spacing;
	float away = distance(CAMERA_POSITION_WORLD.xz, xz);
	vec4 ground = textureLod(ground_map, on_map(xz), 0.0);
	float temperature = -15.0 + 45.0 * ground.r, moist = ground.g, light = ground.b;
	float low = land_height_fast(xz), rim = crag_at(xz).y;
	// Cells beside or behind the view, with room for the width of a tuft.
	vec4 seen = PROJECTION_MATRIX * VIEW_MATRIX * vec4(xz.x, low, xz.y, 1.0);
	bool aside = abs(seen.x) > seen.w + 2.0 + 2.0 * PROJECTION_MATRIX[0][0];
	// Most cells hold no tuft: they stop here, before the costly readings.
	if (light < 0.25 || away > reach.y || away < reach.x * 0.8 || low < 2.0 || aside || cave_rim(xz) < 1.6 + 1.4 * fractal(xz / 5.0) || abs(rim) < CRAG_REACH || crag_sand(rim, low) > dice.y) {
		POSITION = vec4(2.0, 2.0, 2.0, 1.0);
	} else {
		float y = land_height(xz);
		vec3 n = land_normal(xz, 2.0);
		float meadow = smoothstep(0.30, 0.55, fractal(xz / 21.0) + 0.25 * fractal(xz / 5.0));
		float room = smoothstep(0.25, 0.75, light) * smoothstep(2.4, 3.6, y) * smoothstep(0.78, 0.86, n.y) * smoothstep(-2.0, 2.0, temperature) * smoothstep(14.0, 11.5, ground.a * 20.0);
		float cover = room * mix(0.7, 1.0, meadow) * mix(0.6, 1.0, smoothstep(0.05, 0.4, moist));
		float grown = step(hash12(own + 33.1), cover) * smoothstep(reach.y, reach.y * 0.8, away) * (reach.x > 0.0 ? smoothstep(reach.x * 0.8, reach.x, away) : 1.0);
		float tall = mix(0.16, 0.55, smoothstep(0.08, 0.6, moist)) * mix(0.45, 1.0, meadow) * (0.6 + 0.8 * dice.x) * mix(0.3, 1.0, smoothstep(1.0, 8.0, temperature));
		up_blade = UV.y;
		open_sky = 0.12 + 0.88 * light * light;
		float turn = dice.y * 6.2832;
		mat2 r = mat2(vec2(cos(turn), sin(turn)), vec2(-sin(turn), cos(turn)));
		vec3 p = VERTEX;
		float wide = spacing / 0.25;
		p.xz = r * p.xz * mix(1.0, 1.5, smoothstep(1.0, 2.5, wide)) * (0.7 + tall);
		p.y *= tall;
		float push = wind.z * gust(xz);
		float flex = up_blade * up_blade * tall;
		vec2 blow = wind.xy * min(push * 0.045, 0.9) * (0.8 + 0.3 * sin(clock * 6.0 + dice.x * 9.0 + xz.x)) * flex;
		p.xz += blow;
		p.y -= dot(blow, blow) * 0.5 / max(tall, 0.1);
		world = vec3(xz.x, y - 0.02, xz.y) + p * grown;
		float dry = smoothstep(0.42, 0.14, moist) + (hash12(own + 7.7) - 0.5) * 0.35;
		tint = mix(vec3(0.095, 0.165, 0.032), vec3(0.42, 0.33, 0.13), clamp(dry, 0.0, 1.0));
		tint = mix(tint, vec3(0.20, 0.17, 0.06), smoothstep(6.0, 1.0, temperature) * 0.6) * (0.8 + 0.4 * dice.y);
		sunny = cloud_light(vec3(xz.x, y, xz.y));
		POSITION = grown <= 0.0 ? vec4(2.0, 2.0, 2.0, 1.0) : PROJECTION_MATRIX * VIEW_MATRIX * vec4(sunk(world), 1.0);
		VERTEX = (inverse(MODEL_MATRIX) * vec4(world, 1.0)).xyz;
		MODELVIEW_MATRIX[3].xyz -= VIEW_MATRIX[1].xyz * sinking(world.xz);
		// Blades take the light of the ground they cover, turned a little by their own side.
		NORMAL = normalize(n + vec3(r * NORMAL.xz, 0.0).xzy * 0.35);
	}
}

void fragment() {
	// Godot turns the normals of back faces: both sides keep the light of the ground.
	NORMAL = normalize(FRONT_FACING ? NORMAL : -NORMAL);
	// The tips are paler, the foot is in the shade of the other blades.
	ALBEDO = mix(tint * mix(0.55, 1.2, up_blade), vec3(0.34, 0.31, 0.13), smoothstep(0.7, 1.0, up_blade) * 0.35 * smoothstep(0.4, 0.8, open_sky)) * (1.0 - 0.15 * wetness);
	ALBEDO *= under_leaves(open_sky);
	AO = mix(0.5, 1.0, up_blade) * open_sky;
	ROUGHNESS = 0.65;
	SPECULAR = 0.0;
}

void light() {
	float through = LIGHT_IS_DIRECTIONAL ? sunny : 1.0;
	vec3 lit = ATTENUATION * LIGHT_COLOR / PI * through;
	float behind = pow(clamp(dot(-VIEW, LIGHT), 0.0, 1.0), 3.0);
	DIFFUSE_LIGHT += lit * (0.15 + 0.85 * clamp(dot(NORMAL, LIGHT), 0.0, 1.0) + vec3(0.9, 0.9, 0.3) * behind * up_blade);
}
