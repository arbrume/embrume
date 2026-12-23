// Wind sway and level fading, shared by bark, leaves and impostors.
#include "res://shaders/land.gdshaderinc"

uniform float frame_index;

// Wind over a place: gusts roll over the land at the speed of the wind.
float gust(vec2 xz) {
	vec2 p = xz - wind.xy * wind.z * clock * 0.8;
	return 0.45 + 1.1 * value_noise(p / 38.0) * value_noise(p / 11.0 + 3.0) + 0.25 * value_noise(p / 90.0);
}

// Moves a point of a plant. `place` holds its place along the trunk and along its branch,
// its flutter and the phase of its branch; `height` its height above the ground.
vec3 sway(vec3 at, vec3 foot, vec4 place, float height, float phase) {
	float strength = wind.z * gust(foot.xz);
	vec3 along = vec3(wind.x, 0.0, wind.y);
	float stiff = 0.0011 * strength * strength / (1.0 + 0.02 * strength * strength);
	float slow = sin(clock * 6.2832 * 0.9 / sqrt(max(height, 1.0) * 0.35 + 0.5) + phase * 6.28);
	float bend = place.x * place.x * height * stiff * (0.35 + 0.16 * slow);
	vec3 out_at = at + along * bend;
	float own = clock * (2.2 + 2.0 * place.w) + 6.2832 * (place.w + phase);
	float limb = place.y * place.y * (0.006 * strength) * min(height * 0.12, 1.6);
	out_at += (along * (0.6 + 0.5 * sin(own)) + vec3(0.0, 0.35 * sin(own * 1.3 + 1.0), 0.0)) * limb;
	float quick = clock * (7.0 + 5.0 * place.w) + dot(at, vec3(3.1, 2.3, 2.7));
	float leaf = place.z * 0.0045 * min(strength, 16.0);
	out_at += vec3(sin(quick), 0.7 * sin(quick * 1.21 + 2.0), cos(quick * 0.93)) * leaf;
	out_at.y -= 0.5 * bend * bend / max(height, 1.0);
	return out_at;
}

// Share of a level drawn at a distance: it fades in after `range.x` and out before `range.y`.
float level_share(float away, vec2 range) {
	float fade_in = range.x > 0.0 ? smoothstep(range.x, range.x / 0.9, away) : 1.0;
	return fade_in * (1.0 - smoothstep(range.y * 0.9, range.y, away));
}
