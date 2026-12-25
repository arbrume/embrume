shader_type spatial;
render_mode cull_back, diffuse_burley;
#include "res://shaders/land.gdshaderinc"
#include "res://shaders/clipmap.gdshaderinc"
#include "res://shaders/ice.gdshaderinc"

uniform sampler2DArray ground_a : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2DArray ground_b : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D canopy_map : filter_linear, repeat_enable;
uniform sampler2D species_map : filter_nearest, repeat_enable;
uniform float tile_size[16];
// Linear colour of the foliage by species.
uniform vec3 foliage[48];
uniform float sea_level = 0.0;
uniform float season_snow = 0.0;

// The layers of `tools/ground.py`.
const int SAND = 0, WET_SAND = 1, PEBBLES = 2, GRASS = 3, DRY_GRASS = 4, NEEDLES = 5, LEAVES = 6, MOSS = 7,
		DARK_LITTER = 8, GREY_ROCK = 9, CLIFF = 10, SCREE = 11, RED_EARTH = 12, MUD = 13, SNOW = 14, SEA_ROCK = 15;

varying vec3 world;

struct Surface {
	vec3 color;
	float height;
	vec2 normal;
	float rough;
	float ao;
};

void vertex() {
	vec2 xz = clipmap(VERTEX, MODEL_MATRIX[3].xyz);
	world = vec3(xz.x, land_height(xz), xz.y);
	VERTEX = (inverse(MODEL_MATRIX) * vec4(world, 1.0)).xyz;
	MODELVIEW_MATRIX[3].xyz -= VIEW_MATRIX[1].xyz * sinking(world.xz);
	NORMAL = vec3(0.0, 1.0, 0.0);
}

Surface read_layer(int layer, vec2 at, float away) {
	vec2 uv = at / tile_size[layer];
	vec4 a = texture(ground_a, vec3(uv, float(layer)));
	vec4 b = texture(ground_b, vec3(uv, float(layer)));
	// A second reading, larger and turned, hides the repetition from afar.
	vec2 wide = mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8)) * uv * 0.137;
	vec4 a2 = texture(ground_a, vec3(wide, float(layer)));
	float far = 0.25 + 0.45 * smoothstep(15.0, 120.0, away);
	Surface s;
	s.color = mix(a.rgb, a2.rgb, far);
	s.height = mix(a.a, a2.a, far * 0.5);
	s.normal = (b.xy * 2.0 - 1.0) * (1.0 - 0.6 * smoothstep(20.0, 200.0, away));
	s.rough = b.b;
	s.ao = b.a;
	return s;
}

// Blends by height, so that sand fills the gaps between stones first.
Surface over(Surface low, Surface high, float share) {
	float a = low.height + 1.0 - share * 2.0, b = high.height + share * 2.0 - 1.0;
	float w = clamp((b - a) / 0.35 + 0.5, 0.0, 1.0);
	w = share <= 0.001 ? 0.0 : share >= 0.999 ? 1.0 : w;
	return Surface(mix(low.color, high.color, w), mix(low.height, high.height, w), mix(low.normal, high.normal, w),
			mix(low.rough, high.rough, w), mix(low.ao, high.ao, w));
}

// The photographed ground covers are brighter and warmer than most of the soils they stand for.
Surface soil(int layer, vec2 at, float away) {
	Surface s = read_layer(layer, at, away);
	if (layer == DRY_GRASS) {
		s.color *= 0.72;
	} else if (layer == LEAVES) {
		s.color = mix(vec3(dot(s.color, vec3(0.2126, 0.7152, 0.0722))), s.color, 0.62) * 0.8;
	}
	return s;
}

void fragment() {
	if (covered_by_finer(world.xz)) {
		discard;
	}
	float away = distance(CAMERA_POSITION_WORLD, world);
	// The patterns belong to the true place, from whichever side of the seam it is seen.
	vec3 here = vec3(wrap(world.x), world.yz);
	vec3 n = land_normal(here.xz, 3.0);
	float slope = 1.0 - n.y;
	vec4 ground = texture(ground_map, on_map(here.xz));
	float temperature = -15.0 + 45.0 * ground.r;
	float moist = ground.g, light = ground.b, wet = ground.a * 20.0;
	float broad = fractal(here.xz / 37.0), fine = fractal(here.xz / 6.3 + 40.0);
	float patchy = 0.6 * broad + 0.4 * fine;

	// Soil and litter by climate and by the shade of the canopy.
	float shade = smoothstep(0.75, 0.35, light);
	int open_ground = temperature < 3.5 ? MOSS : moist < 0.16 ? (temperature > 21.0 ? RED_EARTH : DRY_GRASS) : moist < 0.36 ? DRY_GRASS : GRASS;
	int litter = temperature < 8.5 ? NEEDLES : temperature > 21.5 && moist > 0.5 ? DARK_LITTER : LEAVES;
	int second = temperature < 8.5 ? MOSS : moist > 0.55 ? GRASS : moist < 0.3 ? RED_EARTH : MUD;
	Surface s = soil(open_ground, here.xz, away);
	s = over(s, read_layer(second, here.xz, away), smoothstep(0.42, 0.75, patchy) * 0.8);
	s = over(s, soil(litter, here.xz, away), clamp(shade * 1.15 + (fine - 0.5) * 0.5, 0.0, 1.0));
	// The grass texture was photographed in late summer: green it where water allows.
	float green = smoothstep(0.25, 0.6, moist) * (1.0 - 0.7 * shade) * smoothstep(1.0, 6.0, temperature);
	s.color = mix(s.color, s.color * vec3(0.52, 0.80, 0.42), green * 0.85);
	// Marsh.
	s = over(s, read_layer(MUD, here.xz, away), smoothstep(8.2, 9.2, wet) * smoothstep(0.3, 0.6, patchy));
	s.color *= mix(vec3(0.82), vec3(1.12), broad);

	// Shores: sand in the bays, pebbles on open coasts, wet below the swash.
	float level = here.y - sea_level + (fine - 0.5) * 1.2;
	float beach = 1.0 - smoothstep(1.7, 3.0, level);
	if (beach > 0.0) {
		float stony = smoothstep(0.50, 0.62, fractal(here.xz / 420.0) + slope * 1.5);
		Surface shore = over(read_layer(SAND, here.xz, away), read_layer(PEBBLES, here.xz, away), stony);
		shore = over(shore, read_layer(WET_SAND, here.xz, away), (1.0 - smoothstep(0.1, 0.9, level)) * (1.0 - stony));
		// Coral sand is pale.
		shore.color *= mix(vec3(1.0), vec3(1.9, 1.95, 2.1), smoothstep(20.0, 24.0, temperature) * (1.0 - stony));
		s = over(s, shore, beach);
	}
	// Pebbles in the beds of the streams.
	float bed = smoothstep(11.0, 14.5, wet);
	if (bed > 0.0) {
		s = over(s, read_layer(PEBBLES, here.xz, away), bed);
	}
	// Rock where the soil slides off, scree below it.
	float bare = smoothstep(0.20, 0.34, slope + (patchy - 0.5) * 0.18);
	float stones = smoothstep(0.13, 0.22, slope + (fine - 0.5) * 0.12) * (1.0 - bare) * (1.0 - 0.6 * shade);
	if (stones > 0.0) {
		s = over(s, read_layer(SCREE, here.xz, away), stones * 0.8);
	}
	vec3 up = n;
	if (bare > 0.0) {
		int rock = level < 4.0 ? SEA_ROCK : fractal(here.xz / 900.0) > 0.5 ? GREY_ROCK : CLIFF;
		// Projected from the side the face looks to, half and half on the edges.
		float east = smoothstep(-0.15, 0.15, abs(n.x) - abs(n.z));
		Surface r;
		if (east < 1.0) {
			r = read_layer(rock, here.xy, away);
		}
		if (east > 0.0) {
			Surface other = read_layer(rock, here.zy, away);
			r = east < 1.0 ? over(r, other, east) : other;
		}
		float strata = value_noise(vec2(here.y * 0.45 + broad * 3.0, 3.0));
		r.color *= mix(0.72, 1.12, strata);
		// Lichen and moss on wet rock.
		r.color = mix(r.color, vec3(0.10, 0.12, 0.05), smoothstep(0.5, 0.9, moist) * smoothstep(0.45, 0.75, fine) * 0.6);
		s = over(s, r, bare);
	}
	// Snow lies where the air stays cold.
	float cold = smoothstep(1.4, -1.2, temperature + (broad - 0.5) * 2.0 - season_snow * 12.0) * smoothstep(0.42, 0.24, slope);
	if (cold > 0.0) {
		Surface snow = read_layer(SNOW, here.xz, away);
		snow.color *= vec3(0.62, 0.64, 0.68);
		s = over(s, snow, cold);
	}
	// Forests seen from afar: past the drawn trees the ground takes the colour of the crowns.
	vec4 canopy = texture(canopy_map, on_map(here.xz));
	int species = int(texture(species_map, on_map(here.xz) + (vec2(fine, broad) - 0.5) * vec2(0.001, 0.002)).b * 255.0 + 0.5);
	float crowns = canopy.g * smoothstep(900.0, 2400.0, away);
	if (species > 0 && crowns > 0.0) {
		float texture_of_crowns = value_noise(here.xz / 5.0) * 0.6 + value_noise(here.xz / 13.0) * 0.4;
		s.color = mix(s.color, foliage[species - 1] * mix(0.35, 1.0, texture_of_crowns), crowns);
		s.normal *= 1.0 - crowns;
		s.rough = mix(s.rough, 1.0, crowns);
		s.ao = mix(s.ao, 0.8, crowns);
	}

	// The shelves of ice (`embrume_world::ice`): snow on top, bare ice in the cliffs and clefts.
	float shelf = smoothstep(0.86, 0.92, canopy.a);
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
	up = normalize(n + (t * s.normal.x - b * s.normal.y) * 0.8);
	NORMAL = normalize((VIEW_MATRIX * vec4(up, 0.0)).xyz);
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
	AO = s.ao * mix(0.14 + 0.86 * light * light, 0.55, smoothstep(200.0, 500.0, away) * shade);
	SPECULAR = mix(mix(0.05, 0.3, soaked) * light * light, 0.5, film);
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
