// Draws the clouds of one moment on a panorama of the upper half of the sky (`clouds.gd`):
// their light, and the share of the sky they hide.
shader_type canvas_item;
render_mode unshaded, blend_disabled;
#include "res://shaders/land.gdshaderinc"
#include "res://shaders/air.gdshaderinc"
#include "res://shaders/panorama.gdshaderinc"

uniform sampler3D cloud_noise : repeat_enable, filter_linear;
uniform vec3 moon_direction = vec3(0.0, 1.0, 0.0);
// The moment drawn: all the strips of a panorama must show the same.
uniform sampler2D weather : filter_linear, repeat_enable;
uniform vec3 eye;
uniform vec3 light_direction;
uniform vec2 drift;
uniform float moment;
uniform vec2 panorama_size;

const float BASE = 1350.0;
// Sides of the noises, about 1900 and 430 m: a whole number of them goes around the world.
const float WIDE = WORLD_WIDTH / 17.0;
const float SMALL = WORLD_WIDTH / 76.0;

float cloud_density(vec3 p, vec4 w, bool detailed) {
	float cover = w.r, layer = w.g;
	float thick = mix(950.0, 2100.0, smoothstep(0.35, 1.0, cover)) * mix(1.0, 0.75, layer);
	float h = (p.y - BASE) / thick;
	if (h < 0.0 || h > 1.0) {
		return 0.0;
	}
	float shape = cloud_shape(p.xz + cloud_drift - drift, cover);
	// Heaps have flat bases and round tops; layers fill their height.
	float profile = smoothstep(0.0, 0.08, h) * mix(1.0 - smoothstep(0.25, 1.0, h), 1.0 - smoothstep(0.75, 1.0, h), layer);
	vec3 q = p - vec3(drift.x, 0.0, drift.y);
	float body = shape * profile;
	if (body <= 0.0) {
		return 0.0;
	}
	float n = texture(cloud_noise, q / WIDE).r;
	body = clamp((body - (1.0 - n) * mix(0.95, 0.6, layer)) / 0.35, 0.0, 1.0);
	if (detailed && body > 0.0) {
		float small = texture(cloud_noise, q / SMALL + vec3(0.0, -moment * 0.004, 0.0)).g;
		body = clamp(body - (1.0 - small) * 0.42 * (1.0 - body * 0.6), 0.0, 1.0);
	}
	return body * 0.045 * mix(1.0, 1.4, layer);
}

float henyey(float mu, float g) {
	return 0.0795775 * (1.0 - g * g) / pow(1.0 + g * g - 2.0 * g * mu, 1.5);
}

vec4 clouds(vec3 dir, vec3 light, vec3 light_color, vec3 sky_color, float noise) {
	float start = way_to_layer(dir, max(BASE - eye.y, 0.0)), end = way_to_layer(dir, max(BASE + 2100.0 - eye.y, 1.0));
	end = min(end, start + 9000.0);
	if (start > 45000.0) {
		return vec4(0.0, 0.0, 0.0, 1.0);
	}
	const int STEPS = 176;
	float size = (end - start) / float(STEPS);
	float mu = dot(dir, light);
	float phase = mix(henyey(mu, 0.75), henyey(mu, -0.18), 0.45);
	float passed = 1.0;
	vec3 sum = vec3(0.0);
	float mean_way = 0.0, weight = 0.0;
	for (int i = 0; i < STEPS; i++) {
		float t = start + (float(i) + noise) * size;
		vec3 p = eye + dir * t;
		// Height over the curved sea.
		p.y += dot(dir.xz, dir.xz) * t * t * horizon.w;
		vec4 w = textureLod(weather, on_weather(p.xz), 0.0);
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

void fragment() {
	vec3 above = vec3(0.0, GROUND + 1520.0, 0.0);
	vec3 color = sunlight(above, light_direction) * SUN;
	vec3 by = light_direction;
	if (by.y < -0.07) {
		by = moon_direction;
		color = vec3(0.028, 0.036, 0.05) * smoothstep(0.0, 0.1, by.y);
	}
	float high = clamp(light_direction.y * 1.6 + 0.12, 0.0, 1.0);
	vec3 ambient = vec3(0.20, 0.30, 0.48) * SUN * 0.13 * high + vec3(0.0012, 0.0018, 0.003);
	vec4 c = clouds(from_panorama(FRAGCOORD.xy / panorama_size), by, color, ambient, interleaved_noise(FRAGCOORD.xy));
	COLOR = vec4(c.rgb, 1.0 - c.a);
}
