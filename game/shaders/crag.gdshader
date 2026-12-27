// The limestone of the cliffs, bed over bed, and the sand in their caves. Their tops go over into the
// ground of the height map (`ground.gdshaderinc`).
shader_type spatial;
render_mode cull_back, diffuse_burley;
#include "res://shaders/land.gdshaderinc"
#include "res://shaders/ground.gdshaderinc"

uniform bool sand = false;

varying vec3 world;
varying vec3 facing;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	facing = NORMAL;
	MODELVIEW_MATRIX[3].xyz -= VIEW_MATRIX[1].xyz * sinking(world.xz);
}

// In whole numbers: a hash of rounded ones differs between neighbours, which tears the relief.
float dice(ivec3 p) {
	uvec3 q = uvec3(p) * uvec3(1597334673u, 3812015801u, 2798796415u);
	uint h = (q.x ^ q.y ^ q.z) * 1597334673u;
	h = (h ^ (h >> 15u)) * 2246822519u;
	return float(h >> 8u) / 16777215.0;
}

float solid_noise(vec3 p) {
	vec3 low_corner = floor(p), f = p - low_corner;
	ivec3 i = ivec3(low_corner);
	f = f * f * (3.0 - 2.0 * f);
	vec4 low = vec4(dice(i), dice(i + ivec3(1, 0, 0)), dice(i + ivec3(0, 1, 0)), dice(i + ivec3(1, 1, 0)));
	vec4 high = vec4(dice(i + ivec3(0, 0, 1)), dice(i + ivec3(1, 0, 1)), dice(i + ivec3(0, 1, 1)), dice(i + ivec3(1, 1, 1)));
	vec4 m = mix(low, high, f.z);
	return mix(mix(m.x, m.y, f.x), mix(m.z, m.w, f.x), f.y);
}

float rough_noise(vec3 p) {
	return 0.55 * solid_noise(p) + 0.28 * solid_noise(p * 2.03 + 7.0) + 0.17 * solid_noise(p * 4.1 + 3.0);
}

// Height of the fine relief of a face: lumps, thin beds that stand out, and pits.
float relief(vec3 p, float bed, float face) {
	float pit = solid_noise(p * 4.3);
	// The beds thin out and swell along the face, so that no line runs on like a rule.
	float swell = bed + 0.22 * solid_noise(vec3(p.xz * 0.35, bed * 0.8));
	float strength = smoothstep(0.25, 0.7, solid_noise(p * vec3(0.3, 0.9, 0.3) + 11.0));
	float thin = strength * (0.06 * solid_noise(vec3(swell * 5.0, p.xz * 0.4)) + 0.02 * solid_noise(vec3(swell * 13.0, p.xz * 0.9)));
	return 0.26 * rough_noise(p * 2.1) + 0.6 * face * thin - 0.07 * pit * pit * pit;
}

// The rock at a place: `bed` is the height in the stack of beds.
Surface rock_cover(vec3 p, vec3 base, float bed, float fill, float face, float away, inout vec3 n) {
	float near = 1.0 - smoothstep(60.0, 160.0, away);
	float own = 0.13, level = n.y;
	if (near > 0.0) {
		float e = max(0.012, away * 0.0012);
		own = relief(p, bed, face);
		vec3 rise = vec3(relief(p + vec3(e, 0, 0), bed, face), relief(p + vec3(0, e, 0), bed + e, face), relief(p + vec3(0, 0, e), bed, face)) - own;
		rise /= e;
		n = normalize(n - (rise - n * dot(rise, n)) * near);
	}
	// The grain of the photographed rock, without its colour, from each side that the face looks to.
	vec3 share = max(pow(abs(n), vec3(4.0)) - 0.02, vec3(0.0));
	share /= share.x + share.y + share.z;
	Surface s = Surface(vec3(0.0), 0.0, vec2(0.0), 0.0, 0.0);
	vec3 bump = vec3(0.0);
	for (int k = 0; k < 3; k++) {
		if (share[k] > 0.0) {
			Surface side = read_layer(GREY_ROCK, k == 0 ? p.zy : k == 1 ? p.xz : p.xy, away);
			s = Surface(s.color + share[k] * side.color, s.height + share[k] * side.height, vec2(0.0), 0.0, s.ao + share[k] * side.ao);
			vec2 b = side.normal * share[k];
			bump += k == 0 ? vec3(0.0, -b.y, b.x) : k == 1 ? vec3(b.x, 0.0, b.y) : vec3(b.x, -b.y, 0.0);
		}
	}
	n = normalize(n + 0.7 * bump);
	float grain = dot(s.color, vec3(0.2126, 0.7152, 0.0722)) / 0.36;
	float bands = solid_noise(vec3(bed * 3.1, p.xz * 0.05)) * 0.6 + solid_noise(vec3(bed * 11.0, p.xz * 0.15)) * 0.4;
	// The light of the game is stronger than that of the photographs the colours come from.
	base = max(mix(vec3(dot(base, vec3(0.2126, 0.7152, 0.0722))), base, 1.25), vec3(0.0)) * 0.72;
	vec3 color = base * mix(1.0, 0.72 + 0.56 * bands, face * (1.0 - 0.6 * fill)) * mix(1.0, clamp(grain, 0.4, 1.7), 0.45);
	color *= 1.0 - 0.3 * smoothstep(0.14, 0.05, own) * near;
	float runs = smoothstep(0.55, 0.8, rough_noise(vec3(p.x * 1.1, p.y * 0.07, p.z * 1.1))) * face;
	color = mix(color, color * vec3(0.55, 0.52, 0.5), 0.45 * runs);
	// The tops of the ledges are grey with weather and lichen.
	float ledge = smoothstep(0.65, 0.95, level) * smoothstep(2.0, 5.0, p.y);
	color = mix(color, vec3(0.44, 0.37, 0.25) * (0.7 + 0.5 * bands), 0.45 * ledge);
	s.color = color;
	s.rough = 0.93;
	return s;
}

void fragment() {
	float away = distance(CAMERA_POSITION_WORLD, world);
	vec3 here = vec3(wrap(world.x), world.yz);
	vec3 n = normalize(facing);
	float sky = UV2.x;
	vec4 ground = texture(ground_map, on_map(here.xz));
	ground.b = sand ? 1.0 : ground.b;
	float rim = crag_at(here.xz).y;
	float earth = sand ? 1.0 : COLOR.a * smoothstep(0.55, 0.8, n.y);
	// At the edge of the cliffs' reach the ground is that of the height map.
	float edge = sand ? 0.0 : smoothstep(8.0, CRAG_REACH - 0.5, rim);
	earth = max(earth, edge * smoothstep(0.4, 0.6, n.y));
	vec3 up = n;
	Surface s;
	if (earth < 1.0) {
		float bed = UV.x + 0.10 * (solid_noise(here * 0.9) - 0.5);
		s = rock_cover(here, pow(COLOR.rgb, vec3(2.2)), bed, UV.y, 1.0 - smoothstep(0.5, 0.85, abs(n.y)), away, up);
		s.normal = vec2(0.0);
	}
	if (earth > 0.0) {
		vec3 flat_n = sand ? ground_normal(here.xz, 1.0) : normalize(mix(n, land_normal(here.xz, 3.0), edge));
		Surface soil_here = ground_cover(here, flat_n, ground, away, 99.0, sand ? 1.0 : 0.0);
		vec3 t = normalize(vec3(flat_n.y, -flat_n.x, 0.0)), b = normalize(cross(t, flat_n));
		vec3 soil_up = normalize(flat_n + (t * soil_here.normal.x - b * soil_here.normal.y) * 0.8);
		s = earth < 1.0 ? over(s, soil_here, earth) : soil_here;
		up = normalize(mix(up, soil_up, earth));
	}
	// The spray keeps the foot of the rock wet and dark with weed; green below.
	float splash = here.y + 0.5 * (solid_noise(here * 0.8) - 0.5);
	float wet = sand ? smoothstep(0.9, 0.1, splash) * 0.85 : (1.0 - smoothstep(0.9, 2.1, splash)) * (1.0 - earth);
	if (!sand) {
		s.color = mix(s.color, vec3(0.035, 0.030, 0.022) * (0.7 + 0.9 * s.height), 0.8 * wet);
		s.color = mix(s.color, vec3(0.05, 0.055, 0.03) * (0.5 + s.height), 0.7 * (1.0 - smoothstep(-0.8, 0.1, here.y)));
	}
	float soaked = max(wet, wetness * 0.7 * smoothstep(0.2, 0.6, sky));
	float leaves = mix(1.0, ground.b, earth * step(4.0, here.y));
	NORMAL = normalize((VIEW_MATRIX * vec4(up, 0.0)).xyz);
	ALBEDO = s.color * (1.0 - (sand ? 0.45 : 0.3) * soaked) * under_leaves(leaves);
	ROUGHNESS = mix(s.rough, 0.45, soaked * 0.7);
	AO = s.ao * sky * (0.14 + 0.86 * leaves * leaves);
	SPECULAR = mix(0.05, 0.3, soaked) * sky;
}

void light() {
	float through = LIGHT_IS_DIRECTIONAL ? cloud_light(world) : 1.0;
	// A face that the light only grazes is in the shade of its own relief: the shadow map leaks there.
	float faced = smoothstep(0.14, 0.42, dot(normalize((VIEW_MATRIX * vec4(facing, 0.0)).xyz), LIGHT));
	vec3 lit = ATTENUATION * LIGHT_COLOR / PI * through * faced * clamp(dot(NORMAL, LIGHT), 0.0, 1.0);
	DIFFUSE_LIGHT += lit;
	float gloss = exp2(10.0 * (1.0 - ROUGHNESS));
	SPECULAR_LIGHT += lit * 0.02 * (gloss + 8.0) * 0.125 * pow(clamp(dot(NORMAL, normalize(LIGHT + VIEW)), 0.0, 1.0), gloss);
}
