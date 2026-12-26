shader_type sky;
#include "res://shaders/land.gdshaderinc"
#include "res://shaders/air.gdshaderinc"
#include "res://shaders/panorama.gdshaderinc"

uniform vec3 eye = vec3(0.0);
// Share of the light of the sky that a layer of clouds overhead takes from the air below.
uniform float gloom = 0.0;
// Light of the fog about the eye, and the share of the sky it hides at the horizon.
uniform vec4 fog = vec4(0.0);
uniform float moon_light = 0.5;
uniform vec3 moon_direction = vec3(0.0, 1.0, 0.0);
// The last two panoramas of the clouds, where from and how far along the wind since each.
uniform sampler2D clouds_before : filter_linear, repeat_enable;
uniform sampler2D clouds_after : filter_linear, repeat_enable;
uniform vec3 from_before;
uniform vec3 from_after;
uniform vec2 way_before;
uniform vec2 way_after;
uniform float clouds_mix = 0.0;

// Single scattering, with a constant share of the higher orders.
vec3 atmosphere(vec3 dir, vec3 light, out vec3 passed) {
	vec3 p = vec3(0.0, GROUND + 20.0 + max(eye.y, 0.0), 0.0);
	float way = hits_ground(p, dir) ? -dot(p, dir) - sqrt(max(dot(p, dir) * dot(p, dir) - dot(p, p) + GROUND * GROUND, 0.0)) : exit_distance(p, dir, TOP);
	float mu = dot(dir, light);
	float phase_r = 0.0596831 * (1.0 + mu * mu);
	float g = 0.76;
	float phase_m = 0.1193662 * (1.0 - g * g) * (1.0 + mu * mu) / ((2.0 + g * g) * pow(1.0 + g * g - 2.0 * g * mu, 1.5));
	vec3 depth = vec3(0.0), sum = vec3(0.0);
	float at = 0.0;
	for (int i = 0; i < 14; i++) {
		float next = way * pow(float(i + 1) / 14.0, 2.2);
		vec3 q = p + dir * (at + next) * 0.5;
		vec3 here = density(length(q) - GROUND) * (next - at);
		depth += here;
		vec3 lit = sunlight(q, light);
		float up = clamp(dot(normalize(q), light) * 2.0 + 0.35, 0.0, 1.0);
		vec3 more = vec3(0.045) * up;
		sum += extinction(depth) * ((RAYLEIGH * here.x * phase_r + vec3(MIE) * here.y * phase_m) * lit + (RAYLEIGH * here.x + vec3(MIE) * here.y) * more);
		at = next;
	}
	passed = extinction(depth);
	return sum * SUN;
}

// The clouds of a panorama drawn from `from`, moved by `way` with the wind and seen from `eye`.
vec4 clouds(sampler2D panorama, vec3 from, vec2 way, vec3 dir) {
	if (dir.y <= sin(LOWEST)) {
		return vec4(0.0);
	}
	// Most of what is seen of the clouds hangs about 1800 m high.
	vec3 at = dir * way_to_layer(dir, max(1800.0 - eye.y, 300.0));
	at.xz += eye.xz - from.xz - way;
	at.y = max(1800.0 - from.y, 300.0) - dot(at.xz, at.xz) * horizon.w;
	vec2 uv = to_panorama(normalize(at));
	float edge = 0.5 / float(textureSize(panorama, 0).y);
	return textureLod(panorama, vec2(uv.x, clamp(uv.y, edge, 1.0 - edge)), 0.0);
}

float stars(vec3 dir) {
	vec3 p = dir * 210.0;
	vec3 cell = floor(p);
	float h = hash12(cell.xy + cell.z * 57.0);
	float d = length(fract(p) - 0.5);
	return h > 0.985 ? smoothstep(0.32, 0.0, d) * (h - 0.985) * 66.0 : 0.0;
}

// Middle and radius of the dark plains of the moon, seen with its north up, then how dark.
const vec4 PLAINS[12] = {
	vec4(-0.27, 0.52, 0.30, 0.9), vec4(0.28, 0.45, 0.19, 0.9), vec4(0.47, 0.14, 0.24, 1.0), vec4(0.84, 0.28, 0.10, 1.0),
	vec4(0.76, -0.08, 0.16, 0.8), vec4(0.55, -0.27, 0.10, 0.8), vec4(-0.66, 0.28, 0.27, 0.9), vec4(-0.62, -0.02, 0.24, 0.8),
	vec4(-0.62, -0.42, 0.12, 0.9), vec4(-0.24, -0.34, 0.20, 0.7), vec4(0.02, 0.82, 0.13, 0.6), vec4(0.06, 0.06, 0.13, 0.5)
};

// Brightness of the face of the moon at `p`, in radii from its middle.
float moon_face(vec2 p) {
	float rough = fractal(p * 7.0 + 31.0) - 0.5;
	float dark = 0.0;
	for (int i = 0; i < 12; i++) {
		vec4 plain = PLAINS[i];
		dark = max(dark, plain.w * smoothstep(1.25, 0.75, length(p - plain.xy) / plain.z + rough * 0.9));
	}
	float face = mix(1.0, 0.38, dark) * (1.0 + 0.35 * (fractal(p * 23.0 + 7.0) - 0.5));
	// Young craters throw bright rays: Tycho, Copernicus, Kepler.
	const vec3 YOUNG[3] = { vec3(-0.14, -0.68, 0.55), vec3(-0.33, 0.17, 0.24), vec3(-0.61, 0.14, 0.15) };
	for (int i = 0; i < 3; i++) {
		vec2 d = p - YOUNG[i].xy;
		float r = length(d) / YOUNG[i].z;
		float rays = 0.35 + 0.65 * value_noise(vec2(atan(d.y, d.x) * 4.0 + 40.0, float(i) * 5.0 + 3.5));
		face += 0.38 * rays * exp(-3.5 * r) + 0.25 * smoothstep(0.10, 0.05, r);
	}
	return face;
}

// Radius of the moon in the sky: three times the real one, so that its plains show.
const float MOON = 0.0137;

// The moon in a direction: its light, then how much of the sky behind it hides.
vec4 moon(vec3 dir, vec3 light) {
	vec3 side = normalize(cross(vec3(0.0, 1.0, 0.0), moon_direction));
	vec3 north = cross(moon_direction, side);
	vec2 p = vec2(-dot(dir, side), dot(dir, north)) / MOON;
	float r = length(p);
	if (r > 1.1 || dot(dir, moon_direction) < 0.0) {
		return vec4(0.0);
	}
	float disc = smoothstep(1.04, 0.96, r);
	vec3 n = -side * p.x + north * p.y - moon_direction * sqrt(max(1.0 - r * r, 0.0));
	// Its dust sends the light back to where it comes from: the full moon has no dark limb.
	float lit = smoothstep(-0.02, 0.22, dot(n, light));
	return vec4(vec3(1.0, 0.96, 0.88) * moon_face(p) * lit, 1.0) * disc;
}

void sky() {
	vec3 dir = EYEDIR, passed;
	vec3 light = normalize(sun.xyz);
	vec3 seen = dir;
	seen.y = max(seen.y, -0.002);
	if (AT_CUBEMAP_PASS && dir.y < 0.02) {
		// What the waves and the undersides of things see below the horizon is the sea.
		seen.y = 0.03 + 0.5 * abs(dir.y);
	}
	vec3 color = atmosphere(normalize(seen), light, passed);
	color = mix(color, vec3(dot(color, vec3(0.25, 0.6, 0.15))) * vec3(0.92, 1.0, 1.08) * 0.34, gloom);
	float disc = smoothstep(0.99996, 0.99999, dot(dir, light));
	vec4 c = mix(clouds(clouds_before, from_before, way_before, dir), clouds(clouds_after, from_after, way_after, dir), clouds_mix);
	// A thin cloud is brighter than the stars behind it.
	float clear = pow(1.0 - c.a, 5.0) * (1.0 - gloom);
	vec4 face = moon(dir, light);
	// The first stars come out as the sun is five degrees down, the last ones at eighteen.
	float shining = stars(dir) * 0.35 * smoothstep(0.02, 0.2, dir.y) * smoothstep(-0.08, -0.30, light.y) * clear;
	vec3 night = vec3(0.0024, 0.0042, 0.0085) + vec3(shining) * (1.0 - face.a);
	night += vec3(0.02, 0.025, 0.035) * pow(max(dot(dir, moon_direction), 0.0), 60.0) * 0.2;
	color += (night + face.rgb * moon_light * (1.0 - gloom) * pow(1.0 - c.a, 2.0)) * smoothstep(0.02, -0.18, light.y) * passed;
	if (AT_CUBEMAP_PASS) {
		color *= mix(1.0, 0.25, smoothstep(0.0, -0.25, dir.y));
	} else {
		color += vec3(900.0) * disc * passed * (1.0 - gloom);
	}
	COLOR = mix(color * (1.0 - c.a) + c.rgb, fog.rgb, fog.a * mix(1.0, 0.93, smoothstep(0.1, 0.9, dir.y)));
}
