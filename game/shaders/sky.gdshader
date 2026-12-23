shader_type sky;
#include "res://shaders/land.gdshaderinc"
#include "res://shaders/air.gdshaderinc"
#include "res://shaders/panorama.gdshaderinc"

uniform vec3 eye = vec3(0.0);
// Share of the light of the sky that a layer of clouds overhead takes from the air below.
uniform float gloom = 0.0;
// Light of the fog about the eye, and the share of the sky it hides at the horizon.
uniform vec4 fog = vec4(0.0);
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
	if (dir.y <= 0.0) {
		return vec4(0.0);
	}
	// Most of what is seen of the clouds hangs about 1800 m high.
	vec3 at = dir / max(dir.y, 0.01) * max(1800.0 - eye.y, 300.0);
	at.xz += eye.xz - from.xz - way;
	at.y *= max(1800.0 - from.y, 300.0) / max(1800.0 - eye.y, 300.0);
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
	vec3 night = vec3(0.0010, 0.0016, 0.0030) + vec3(stars(dir)) * 0.35 * smoothstep(0.02, 0.2, dir.y);
	float moon = smoothstep(0.99994, 0.99997, dot(dir, moon_direction));
	night += vec3(0.9, 0.88, 0.8) * moon * 1.5 + vec3(0.02, 0.025, 0.035) * pow(max(dot(dir, moon_direction), 0.0), 60.0) * 0.2;
	color += night * smoothstep(0.02, -0.18, light.y) * passed;
	if (AT_CUBEMAP_PASS) {
		color *= mix(1.0, 0.25, smoothstep(0.0, -0.25, dir.y));
	} else {
		color += vec3(900.0) * disc * passed * (1.0 - gloom);
	}
	vec4 c = mix(clouds(clouds_before, from_before, way_before, dir), clouds(clouds_after, from_after, way_after, dir), clouds_mix);
	COLOR = mix(color * (1.0 - c.a) + c.rgb, fog.rgb, fog.a * mix(1.0, 0.93, smoothstep(0.1, 0.9, dir.y)));
}
