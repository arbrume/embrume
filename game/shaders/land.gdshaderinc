// The height map and what every shader reads of the world.
#ifndef LAND
#define LAND
#include "res://shaders/horizon.gdshaderinc"

global uniform sampler2D height_map : filter_linear, repeat_enable;
global uniform sampler2D ground_map : filter_linear, repeat_enable;
global uniform sampler2D weather_map : filter_linear, repeat_enable;
global uniform sampler2D noise_map : filter_linear, repeat_enable;
global uniform float weather_span;
global uniform vec2 cloud_drift;
global uniform vec4 wind;
// Way of the wind since the start, in meters, then its direction summed over the seconds.
global uniform vec4 wind_drift;
global uniform vec4 sun;
global uniform float clock;
global uniform float frame;
global uniform float wetness;
// Height the waves run up the shores to, in meters.
global uniform float run_up;

// Where a place is on the maps, which repeat in x: beyond the poles their last row goes on.
vec2 on_map(vec2 xz) {
	return vec2(xz.x / WORLD_WIDTH + 0.5, clamp(xz.y / WORLD_DEPTH + 0.5, 0.00025, 0.99975));
}

float hash12(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * 0.1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

// Random values joined smoothly: the filter of the texture does the mixing.
float value_noise(vec2 p) {
	vec2 i = floor(p), f = p - i;
	f = f * f * (3.0 - 2.0 * f);
	return textureLod(noise_map, (i + f + 0.5) / 512.0, 0.0).r;
}

float fractal(vec2 p) {
	return 0.5 * value_noise(p) + 0.27 * value_noise(p * 2.03 + 17.1) + 0.15 * value_noise(p * 4.1 + 5.3) + 0.08 * value_noise(p * 8.3 + 1.7);
}

// The same with features of `size` meters, closed around the world: the last two features before the
// seam turn into those that lead up to it from the other side.
float fractal_around(vec2 xz, float size, vec2 from) {
	vec2 at = vec2(wrap(xz.x), xz.y);
	float n = fractal(at / size + from);
	float turn = smoothstep(0.5 * WORLD_WIDTH - 2.0 * size, 0.5 * WORLD_WIDTH, at.x);
	return turn > 0.0 ? mix(n, fractal(vec2(at.x - WORLD_WIDTH, at.y) / size + from), turn) : n;
}

vec4 catmull(float t) {
	float a = t * t, b = a * t;
	return 0.5 * vec4(-b + 2.0 * a - t, 3.0 * b - 5.0 * a + 2.0, -3.0 * b + 4.0 * a + t, b - a);
}

// The same Catmull-Rom surface as `Grid::sample_cubic`, which the player walks on.
float land_height(vec2 xz) {
	ivec2 size = textureSize(height_map, 0);
	float apart = WORLD_WIDTH / float(size.x);
	vec2 u = vec2(xz.x / apart - 0.5, clamp((xz.y + 0.5 * WORLD_DEPTH) / apart - 0.5, 0.0, float(size.y - 1)));
	ivec2 i = ivec2(floor(u)) + ivec2(size.x / 2, 0);
	vec4 wx = catmull(fract(u.x)), wz = catmull(fract(u.y));
	float sum = 0.0;
	for (int b = 0; b < 4; b++) {
		vec4 row;
		for (int a = 0; a < 4; a++) {
			row[a] = texelFetch(height_map, ivec2((i.x + a - 1 + size.x) % size.x, clamp(i.y + b - 1, 0, size.y - 1)), 0).r;
		}
		sum += wz[b] * dot(row, wx);
	}
	return sum;
}

float land_height_fast(vec2 xz) {
	return textureLod(height_map, on_map(xz), 0.0).r;
}

vec3 land_normal(vec2 xz, float g) {
	vec2 d = vec2(g, 0.0);
	float dx = land_height_fast(xz + d.xy) - land_height_fast(xz - d.xy);
	float dz = land_height_fast(xz + d.yx) - land_height_fast(xz - d.yx);
	return normalize(vec3(-dx, 2.0 * g, -dz));
}

// The maps about the cliffs of the first island (`Crags`): height of the sand and the bed of the sea,
// also under roofs, and distance to the edge of the cliffs, positive in the rock.
global uniform sampler2D crag_ground : filter_linear, repeat_disable;
// Share of the sky that is seen from there.
global uniform sampler2D crag_light : filter_linear, repeat_disable;
// Place of their first sample and count of samples, one per meter; 0 without cliffs.
global uniform vec4 crag_frame;
// As `REACH` of `embrume_world::crags`, to where the cliffs take the place of the height map.
const float CRAG_REACH = 12.0;
// The distance where there are no cliffs.
const float NO_CRAG = 31.75;

// A place on those maps, from 0 to 1.
vec2 on_crags(vec2 xz) {
	return vec2(wrap(xz.x - crag_frame.x - 0.5 * crag_frame.z) + 0.5 * crag_frame.z + 0.5, xz.y - crag_frame.y + 0.5) / max(crag_frame.zw, vec2(1.0));
}

bool about_crags(vec2 uv) {
	return crag_frame.z > 0.0 && all(greaterThan(uv, vec2(0.001))) && all(lessThan(uv, vec2(0.999)));
}

vec2 crag_at(vec2 xz) {
	vec2 uv = on_crags(xz);
	return about_crags(uv) ? textureLod(crag_ground, uv, 0.0).rg : vec2(0.0, NO_CRAG);
}

// 1 where only sand lies about the cliffs, outside the rock: on the whole of a low beach.
float crag_sand(float rim, float height) {
	float low = smoothstep(-28.0, -20.0, rim) * smoothstep(6.0, 4.0, height);
	return max(low, smoothstep(-CRAG_REACH, -CRAG_REACH + 3.0, rim)) * step(rim, 8.0);
}

// Share of the sky at the foot of the cliffs and in their caves.
float crag_sky(vec2 xz, float rim) {
	return abs(rim) < CRAG_REACH ? textureLod(crag_light, on_crags(xz), 0.0).r : 1.0;
}

// 1 along the coast of the cliffs, 0 where the old land begins (`Crags.along`).
float crag_shore(vec2 xz) {
	vec2 uv = on_crags(xz);
	vec2 inside = (0.5 - abs(uv - 0.5)) * crag_frame.zw;
	return crag_frame.z > 0.0 ? smoothstep(0.0, 120.0, min(inside.x, inside.y)) : 0.0;
}

// The ground that is drawn from the height map, with the sand and the bed up to the cliffs.
float ground_height(vec2 xz) {
	vec2 crag = crag_at(xz);
	return abs(crag.y + 2.0) < 10.0 ? crag.x : land_height(xz);
}

vec3 ground_normal(vec2 xz, float g) {
	vec2 crag = crag_at(xz);
	if (abs(crag.y + 2.0) >= 11.0) {
		return land_normal(xz, g);
	}
	vec2 d = vec2(1.0, 0.0);
	float dx = crag_at(xz + d.xy).x - crag_at(xz - d.xy).x;
	float dz = crag_at(xz + d.yx).x - crag_at(xz - d.yx).x;
	return normalize(vec3(-dx, 2.0, -dz));
}

// The bed of the sea, also in the caves of the cliffs.
float bed_fast(vec2 xz) {
	vec2 uv = on_crags(xz);
	return about_crags(uv) ? textureLod(crag_ground, uv, 0.0).r : land_height_fast(xz);
}

// Cover of the clouds over a place: what the sky draws and what shades the ground.
float cloud_shape(vec2 xz, float cover) {
	vec2 p = xz - cloud_drift;
	float n = fractal_around(p, 2600.0, vec2(0.0)) * 0.72 + 0.28 * fractal_around(p, 610.0, vec2(9.0));
	return smoothstep(0.80 - 0.68 * cover, 0.98 - 0.52 * cover, n + 0.12 * cover);
}

// The cave: x, y and z of its mouth and 1 or -1 for its side, then its way in; all 0 without one (`Cave`).
global uniform vec4 cave_mouth;
global uniform vec4 cave_way;
global uniform sampler3D cave_light : filter_linear, repeat_disable;
global uniform sampler2D cave_hole : filter_linear, repeat_disable;
// First corner and size of the maps of the cave, as `embrume_world::cave`.
const vec3 CAVE_LOW = vec3(-8.0, -19.0, -6.0);
const vec3 CAVE_SIZE = vec3(92.0, 38.0, 17.0);

// A place in the frame of the cave, from 0 to 1 in its box: along, aside and up.
vec3 in_cave(vec3 at) {
	vec2 d = at.xz - cave_mouth.xz;
	vec3 own = vec3(dot(d, cave_way.xy), (d.y * cave_way.x - d.x * cave_way.y) * cave_mouth.w, at.y - cave_mouth.y);
	return (own - CAVE_LOW) / CAVE_SIZE;
}

// Share of the light of the sky that comes to a place: 1 in the open.
float daylight(vec3 at) {
	vec3 own = in_cave(at);
	if (cave_mouth.w == 0.0 || any(lessThan(own, vec3(0.02))) || any(greaterThan(own, vec3(0.98)))) {
		return 1.0;
	}
	return textureLod(cave_light, own, 0.0).r;
}

// The sun and the moon reach no deeper than the first bend.
float sun_in_cave(vec3 at) {
	return smoothstep(0.01, 0.08, daylight(at));
}

// Distance of the ground of the hill to the hollow of the cave, negative where it is cut open.
float cave_rim(vec2 xz) {
	vec2 own = in_cave(vec3(xz.x, 0.0, xz.y)).xy;
	if (cave_mouth.w == 0.0 || any(lessThan(own, vec2(0.0))) || any(greaterThan(own, vec2(1.0)))) {
		return 99.0;
	}
	// The samples stand on the corners of the cells.
	vec2 size = vec2(textureSize(cave_hole, 0));
	return textureLod(cave_hole, (own * (size - 1.0) + 0.5) / size, 0.0).r;
}

// Seconds between the waves that run up a shore.
const float SURGE = 8.0;

// Where a shore is in the run of its waves: the share of the wave done, and its strength.
vec2 surge(vec2 xz) {
	float turn = clock / SURGE + 2.2 * fractal(vec2(wrap(xz.x), xz.y) / 85.0);
	return vec2(fract(turn), mix(0.55, 1.0, hash12(vec2(floor(turn), 7.0))));
}

// Height of the edge of the water over the calm sea: a fast rush up, a slow way back.
float swash(vec2 now) {
	float up = sin(clamp((now.x - 0.42) / 0.16, 0.0, 1.0) * 1.5708);
	float back = cos(clamp((now.x - 0.60) / 0.40, 0.0, 1.0) * 1.5708);
	return run_up * now.y * up * back;
}

// Where a place is on the map of the weather, as wide as the world and `weather_span` from north to south.
vec2 on_weather(vec2 xz) {
	return vec2(xz.x / WORLD_WIDTH + 0.5, clamp(xz.y / weather_span + 0.5, 0.006, 0.994));
}

vec4 weather_at(vec2 xz) {
	return textureLod(weather_map, on_weather(xz), 0.0);
}

const float CLOUD_BASE = 1350.0;

// Share of the sunlight that the clouds let through to a place.
float cloud_light(vec3 at) {
	vec2 above = at.xz + sun.xz / max(sun.y, 0.12) * (CLOUD_BASE + 250.0 - at.y);
	float cover = weather_at(above).r;
	return 1.0 - 0.86 * cloud_shape(above, cover);
}

float interleaved_noise(vec2 pixel) {
	return fract(52.9829189 * fract(dot(pixel, vec2(0.06711056, 0.00583715))));
}

// Noise that changes every frame, for the temporal antialiasing to average.
float moving_noise(vec2 pixel, float count) {
	return interleaved_noise(pixel + 5.588238 * mod(count, 64.0));
}

// Colour of the light that `open` of the sky and the leaves above let through.
vec3 under_leaves(float open) {
	return mix(vec3(1.0, 1.0, 0.5), vec3(1.0), open);
}

#endif
