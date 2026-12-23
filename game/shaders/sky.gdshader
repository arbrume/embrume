shader_type sky;
render_mode use_half_res_pass;
#include "res://shaders/land.gdshaderinc"

uniform vec3 eye = vec3(0.0);
uniform float haze = 1.0;
// Share of the light of the sky that a layer of clouds overhead takes from the air below.
uniform float gloom = 0.0;
// Light of the fog about the eye, and the share of the sky it hides at the horizon.
uniform vec4 fog = vec4(0.0);
uniform vec3 moon_direction = vec3(0.0, 1.0, 0.0);
uniform sampler3D cloud_noise : repeat_enable, filter_linear;

const float GROUND = 6360000.0;
const float TOP = 6440000.0;
const vec3 RAYLEIGH = vec3(5.8e-6, 13.6e-6, 33.1e-6);
const vec3 OZONE = vec3(0.65e-6, 1.88e-6, 0.085e-6);
const float MIE = 5.0e-6;
const float SUN = 21.0;

float exit_distance(vec3 p, vec3 d, float radius) {
	float b = dot(p, d), c = dot(p, p) - radius * radius;
	float h = b * b - c;
	return h < 0.0 ? -1.0 : -b + sqrt(h);
}

bool hits_ground(vec3 p, vec3 d) {
	float b = dot(p, d);
	return b < 0.0 && b * b - dot(p, p) + GROUND * GROUND > 0.0;
}

vec3 density(float h) {
	return vec3(exp(-h / 8000.0), exp(-h / 1200.0) * haze, max(0.0, 1.0 - abs(h - 25000.0) / 15000.0));
}

vec3 extinction(vec3 depth) {
	return exp(-(RAYLEIGH * depth.x + vec3(MIE * 1.1) * depth.y + OZONE * depth.z));
}

vec3 depth_to_space(vec3 p, vec3 d) {
	float way = exit_distance(p, d, TOP), at = 0.0;
	vec3 sum = vec3(0.0);
	// Steps that grow with the distance, as the air thins.
	for (int i = 0; i < 6; i++) {
		float next = way * pow(float(i + 1) / 6.0, 2.0);
		sum += density(length(p + d * (at + next) * 0.5) - GROUND) * (next - at);
		at = next;
	}
	return sum;
}

vec3 sunlight(vec3 p, vec3 d) {
	return hits_ground(p, d) ? vec3(0.0) : extinction(depth_to_space(p, d));
}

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

const float BASE = 1350.0;

float cloud_density(vec3 p, vec4 w, bool detailed) {
	float cover = w.r, layer = w.g;
	float thick = mix(950.0, 2100.0, smoothstep(0.35, 1.0, cover)) * mix(1.0, 0.75, layer);
	float h = (p.y - BASE) / thick;
	if (h < 0.0 || h > 1.0) {
		return 0.0;
	}
	float shape = cloud_shape(p.xz, cover);
	// Heaps have flat bases and round tops; layers fill their height.
	float profile = smoothstep(0.0, 0.08, h) * mix(1.0 - smoothstep(0.25, 1.0, h), 1.0 - smoothstep(0.75, 1.0, h), layer);
	vec3 q = p - vec3(cloud_drift.x, 0.0, cloud_drift.y) * 1.0;
	float body = shape * profile;
	if (body <= 0.0) {
		return 0.0;
	}
	float n = texture(cloud_noise, q / 1900.0).r;
	body = clamp((body - (1.0 - n) * mix(0.95, 0.6, layer)) / 0.35, 0.0, 1.0);
	if (detailed && body > 0.0) {
		float small = texture(cloud_noise, q / 430.0 + vec3(0.0, -clock * 0.004, 0.0)).g;
		body = clamp(body - (1.0 - small) * 0.42 * (1.0 - body * 0.6), 0.0, 1.0);
	}
	return body * 0.045 * mix(1.0, 1.4, layer);
}

float henyey(float mu, float g) {
	return 0.0795775 * (1.0 - g * g) / pow(1.0 + g * g - 2.0 * g * mu, 1.5);
}

vec4 clouds(vec3 dir, vec3 light, vec3 light_color, vec3 sky_color, float noise) {
	if (dir.y < 0.012) {
		return vec4(0.0, 0.0, 0.0, 1.0);
	}
	float start = (BASE - eye.y) / dir.y, end = (BASE + 2100.0 - eye.y) / dir.y;
	start = max(start, 0.0);
	end = min(end, start + 9000.0);
	if (start > 45000.0) {
		return vec4(0.0, 0.0, 0.0, 1.0);
	}
	const int STEPS = 44;
	float size = (end - start) / float(STEPS);
	float mu = dot(dir, light);
	float phase = mix(henyey(mu, 0.75), henyey(mu, -0.18), 0.45);
	float passed = 1.0;
	vec3 sum = vec3(0.0);
	float mean_way = 0.0, weight = 0.0;
	for (int i = 0; i < STEPS; i++) {
		float t = start + (float(i) + noise) * size;
		vec3 p = eye + dir * t;
		vec4 w = weather_at(p.xz);
		float here = cloud_density(p, w, t < 14000.0);
		if (here <= 0.0) {
			continue;
		}
		float shade = 0.0, reach = 45.0;
		for (int j = 0; j < 5; j++) {
			shade += cloud_density(p + light * reach, w, false) * reach * 0.9;
			reach *= 1.9;
		}
		// Beer's law, with the light scattered many times (Wrenninge et al. 2013).
		vec3 lit = vec3(0.0);
		float a = 1.0, b = 1.0, c = 1.0;
		for (int o = 0; o < 3; o++) {
			lit += light_color * b * mix(0.0795775, phase, c) * exp(-shade * a);
			a *= 0.28;
			b *= 0.55;
			c *= 0.5;
		}
		float height = clamp((p.y - BASE) / 1500.0, 0.0, 1.0);
		vec3 ambient = sky_color * mix(0.28, 0.95, height);
		float step_passed = exp(-here * size);
		sum += passed * (1.0 - step_passed) * (lit * 6.2 + ambient);
		mean_way += t * passed * (1.0 - step_passed);
		weight += passed * (1.0 - step_passed);
		passed *= step_passed;
		if (passed < 0.01) {
			break;
		}
	}
	// Far clouds sink into the haze.
	float far = weight > 0.0 ? mean_way / weight : 0.0;
	float veil = exp(-far / (26000.0 / min(haze, 3.0))) * (1.0 - smoothstep(30000.0, 45000.0, start));
	return vec4(sum * veil, mix(1.0, passed, veil));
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
	vec3 up = vec3(0.0, GROUND + 20.0, 0.0);
	if (AT_HALF_RES_PASS) {
		vec3 color = sunlight(up + vec3(0.0, 1500.0, 0.0), light) * SUN;
		vec3 by = light;
		if (light.y < -0.07) {
			by = moon_direction;
			color = vec3(0.028, 0.036, 0.05) * smoothstep(0.0, 0.1, by.y);
		}
		float high = clamp(light.y * 1.6 + 0.12, 0.0, 1.0);
		vec3 ambient = vec3(0.20, 0.30, 0.48) * SUN * 0.13 * high + vec3(0.0012, 0.0018, 0.003);
		vec4 c = clouds(dir, by, color, ambient, moving_noise(FRAGCOORD.xy, frame));
		COLOR = c.rgb;
		ALPHA = 1.0 - c.a;
	} else {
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
		vec4 c = vec4(HALF_RES_COLOR.rgb, HALF_RES_COLOR.a);
		COLOR = mix(color * (1.0 - c.a) + c.rgb, fog.rgb, fog.a * mix(1.0, 0.93, smoothstep(0.1, 0.9, dir.y)));
	}
}
