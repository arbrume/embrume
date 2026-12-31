// The ground of the hills and the shores: soil, litter, sand, bare rock and snow by the place. Shared
// by the height map and by the tops of the cliffs, which go over into each other.
#include "res://shaders/covers.gdshaderinc"

uniform sampler2D canopy_map : filter_linear, repeat_enable;
uniform sampler2D species_map : filter_nearest, repeat_enable;
// Linear colour of the foliage by species.
uniform vec3 foliage[48];
uniform float sea_level = 0.0;
uniform float season_snow = 0.0;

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

// `rim` is the distance to the mouth of the cave, and `sandy` 1 where only sand may lie.
Surface ground_cover(vec3 here, vec3 n, vec4 ground, float away, float rim, float sandy) {
	float slope = 1.0 - n.y;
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
	float beach = max(1.0 - smoothstep(1.7, 3.0, level), sandy);
	if (beach > 0.0) {
		float stony = smoothstep(0.50, 0.62, fractal(here.xz / 420.0) + slope * 1.5 - 0.5 * crag_shore(here.xz)) * (1.0 - sandy);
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
	bare = max(bare, smoothstep(1.9, 0.5, rim + 3.0 * (patchy - 0.5) + 1.2 * (fine - 0.5)));
	bare *= 1.0 - sandy;
	float stones = smoothstep(0.13, 0.22, slope + (fine - 0.5) * 0.12) * (1.0 - bare) * (1.0 - 0.6 * shade) * (1.0 - sandy);
	if (stones > 0.0) {
		s = over(s, read_layer(SCREE, here.xz, away), stones * 0.8);
	}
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
		// Laid from above where the rock is nearly flat, or the picture is drawn out.
		float flat_rock = smoothstep(0.62, 0.80, n.y);
		if (flat_rock > 0.0) {
			r = over(r, read_layer(rock, here.xz, away), flat_rock);
		}
		float strata = value_noise(vec2(here.y * 0.45 + broad * 3.0, 3.0));
		r.color *= mix(0.72, 1.12, strata);
		// Lichen and moss on wet rock.
		r.color = mix(r.color, vec3(0.10, 0.12, 0.05), smoothstep(0.5, 0.9, moist) * smoothstep(0.45, 0.75, fine) * 0.6);
		// Old rock about the mouth of the cave, stained by what grows on it.
		r.color *= mix(0.55, 1.0, smoothstep(0.0, 4.0, rim + 2.0 * (fine - 0.5)));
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
	return s;
}
