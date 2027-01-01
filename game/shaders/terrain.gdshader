shader_type spatial;
render_mode cull_back, diffuse_burley;
#include "res://shaders/land.gdshaderinc"
#include "res://shaders/clipmap.gdshaderinc"
#include "res://shaders/ice.gdshaderinc"
#include "res://shaders/ground.gdshaderinc"

varying vec3 world;

void vertex() {
	vec2 xz = clipmap(VERTEX, MODEL_MATRIX[3].xyz);
	world = vec3(xz.x, ground_height(xz), xz.y);
	VERTEX = (inverse(MODEL_MATRIX) * vec4(world, 1.0)).xyz;
	MODELVIEW_MATRIX[3].xyz -= VIEW_MATRIX[1].xyz * sinking(world.xz);
	NORMAL = vec3(0.0, 1.0, 0.0);
}

void fragment() {
	if (covered_by_finer(world.xz)) {
		discard;
	}
	// The mouth of the cave.
	float rim = cave_rim(world.xz);
	if (rim < 0.0) {
		discard;
	}
	// The cliffs stand here (`Crags`), and the caves under them have a floor of their own. Coarse
	// cells far away rise from it to the land.
	vec2 crag = crag_at(world.xz);
	if ((crag.y > 5.0 && crag.y < CRAG_REACH) || (abs(crag.y) <= 5.0 && world.y > crag.x + 2.0)) {
		discard;
	}
	float sandy = crag_sand(crag.y, world.y);
	float away = distance(CAMERA_POSITION_WORLD, world);
	// The patterns belong to the true place, from whichever side of the seam it is seen.
	vec3 here = vec3(wrap(world.x), world.yz);
	vec3 n = ground_normal(here.xz, 3.0);
	float slope = 1.0 - n.y;
	float sky = crag_sky(here.xz, crag.y);
	vec4 ground = texture(ground_map, on_map(here.xz));
	// Trees on the top of a cliff do not shade its foot.
	ground.b = mix(ground.b, 1.0, sandy);
	float light = ground.b, wet = ground.a * 20.0;
	float fine = fractal(here.xz / 6.3 + 40.0);

	Surface s = ground_cover(here, n, ground, away, rim, sandy);

	// The shelves of ice (`embrume_world::ice`): snow on top, bare ice in the cliffs and clefts.
	float shelf = smoothstep(0.86, 0.92, texture(canopy_map, on_map(here.xz)).a);
	if (shelf > 0.0) {
		Surface ice = read_layer(SNOW, world.xz, away);
		ice.color *= vec3(0.60, 0.62, 0.66) * mix(0.80, 1.05, fractal(world.xz * vec2(0.006, 0.02)));
		float face = smoothstep(0.10, 0.40, slope + 0.1 * (fine - 0.5));
		ice.color = mix(ice.color, bare_ice(world, n), face);
		ice.normal *= 1.0 - face;
		ice.rough = mix(ice.rough, 0.45, face);
		s = over(s, ice, shelf);
	}

	vec3 t = normalize(vec3(n.y, -n.x, 0.0)), b = normalize(cross(t, n));
	vec3 up = normalize(n + (t * s.normal.x - b * s.normal.y) * 0.8);
	NORMAL = normalize((VIEW_MATRIX * vec4(up, 0.0)).xyz);
	float level = here.y - sea_level + (fine - 0.5) * 1.2;
	float soaked = max(wetness * 0.7, smoothstep(0.9, 0.1, level) * 0.85);
	soaked = max(soaked, smoothstep(8.0, 10.0, wet) * 0.6);
	// The sand shines where the last wave has just drawn back.
	float film = 0.0;
	if (here.y < 1.5 && away < 600.0) {
		vec2 now = surge(here.xz);
		float reached = smoothstep(0.03, -0.02, here.y - run_up * now.y) * smoothstep(0.42, 0.60, now.x);
		film = reached * smoothstep(1.0, 0.70, now.x);
		soaked = max(soaked, smoothstep(0.05, -0.05, here.y - run_up) * 0.9);
	}
	ALBEDO = s.color * (1.0 - 0.45 * soaked) * under_leaves(light);
	ROUGHNESS = mix(mix(s.rough, 0.38, soaked * 0.7), 0.12, film);
	NORMAL = normalize(mix(NORMAL, (VIEW_MATRIX * vec4(n, 0.0)).xyz, film * 0.85));
	AO = s.ao * mix(0.14 + 0.86 * light * light, 0.55, smoothstep(200.0, 500.0, away) * smoothstep(0.75, 0.35, light)) * sky;
	SPECULAR = mix(mix(0.05, 0.3, soaked) * light * light, 0.5, film) * sky;
}

void light() {
	float through = LIGHT_IS_DIRECTIONAL ? cloud_light(world) : 1.0;
	float n = clamp(dot(NORMAL, LIGHT), 0.0, 1.0);
	vec3 lit = ATTENUATION * LIGHT_COLOR / PI * through * n;
	DIFFUSE_LIGHT += lit;
	vec3 h = normalize(LIGHT + VIEW);
	float gloss = exp2(10.0 * (1.0 - ROUGHNESS));
	SPECULAR_LIGHT += lit * mix(0.012, 0.03, SPECULAR_AMOUNT) * (gloss + 8.0) * 0.125 * pow(clamp(dot(NORMAL, h), 0.0, 1.0), gloss);
}
