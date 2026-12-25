shader_type spatial;
render_mode cull_disabled;
// A square sail that hangs from its yard, rolls up to it and fills with the wind.
#include "res://shaders/land.gdshaderinc"

uniform vec2 size = vec2(4.0, 4.0);
uniform float furled = 1.0;
uniform float fill = 0.0;
// Share of the cloth that is gone.
uniform float torn = 0.0;
// 1 for cloth cooked in resin, dark and with a dull shine.
uniform float proofed = 0.0;
varying vec3 world;

void vertex() {
	float across = UV.x * 2.0 - 1.0, down = UV.y;
	float length_now = size.y * mix(1.0, 0.07, furled);
	float belly = (1.0 - across * across) * sin(down * 2.7) * fill * (1.0 - furled) * size.x * 0.17;
	float flap = sin(clock * 9.0 + across * 5.0 + down * 7.0) * 0.05 * down * (1.0 - fill) * (1.0 - furled);
	VERTEX = vec3(across * size.x * 0.5 * (1.0 - 0.06 * down * fill), -down * length_now, -(belly + flap) - 0.06);
	if (furled > 0.5) {
		VERTEX.z += sin(down * 25.0) * 0.07 * (furled - 0.5) * 2.0;
	}
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	MODELVIEW_MATRIX[3].xyz -= VIEW_MATRIX[1].xyz * sinking(world.xz);
}

void fragment() {
	// Strips hang between long rents, wider towards the foot.
	float rent = fractal(vec2(UV.x * 7.0, UV.y * 1.3) + 3.0) * 1.15 - 0.10 * UV.y;
	if (torn > 0.0 && rent < torn * 0.72) {
		discard;
	}
	NORMAL = normalize(cross(dFdy(VERTEX), dFdx(VERTEX)));
	NORMAL *= sign(dot(NORMAL, VIEW));
	float weave = 0.93 + 0.07 * sin(UV.x * size.x * 210.0) * sin(UV.y * size.y * 210.0);
	float seams = smoothstep(0.0, 0.03, abs(fract(UV.x * 6.0) - 0.5)) * 0.18 + 0.82;
	ALBEDO = mix(vec3(0.66, 0.58, 0.44), vec3(0.36, 0.17, 0.08), proofed) * weave * seams * mix(0.85, 1.05, fractal(UV * 9.0)) * (1.0 - 0.3 * wetness);
	ROUGHNESS = mix(0.9, 0.55, proofed);
	SPECULAR = 0.2;
	BACKLIGHT = ALBEDO * 0.45;
}
