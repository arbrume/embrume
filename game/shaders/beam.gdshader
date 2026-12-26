// A shaft of light that stands on its origin and turns its flat side to the eye.
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
#include "res://shaders/horizon.gdshaderinc"

global uniform float clock;
uniform float height = 1400.0;
uniform float shine = 0.0;
// Share of the light that a meter of air takes away.
uniform float murk = 0.0;
uniform vec3 tint = vec3(0.55, 0.80, 1.0);
uniform float power = 0.55;

varying float far;

void vertex() {
	vec3 to = CAMERA_POSITION_WORLD - MODEL_MATRIX[3].xyz;
	far = length(to.xz);
	vec3 side = far > 0.01 ? normalize(cross(vec3(0.0, 1.0, 0.0), vec3(to.x, 0.0, to.z))) : vec3(1.0, 0.0, 0.0);
	// Widens with the distance so that it never gets thinner than the pixels; its foot is in the ground.
	VERTEX = side * (UV.x - 0.5) * 2.0 * max(20.0, far * 0.048) + vec3(0.0, (1.0 - UV.y) * height - 40.0 * UV.y, 0.0);
	// The whole shaft sinks as its foot does, and stays straight.
	MODELVIEW_MATRIX[3].xyz -= VIEW_MATRIX[1].xyz * sinking(MODEL_MATRIX[3].xz);
}

void fragment() {
	float x = abs(UV.x - 0.5) * 2.0;
	float near = x * 4.0;
	float up = (1.0 - UV.y) * height;
	float shape = exp(-near * near * 45.0) + 0.3 * exp(-near * 5.0) + 0.05 * exp(-x * 3.0) * (1.0 - x);
	shape *= smoothstep(1.0, 0.8, x);
	float waver = 0.93 + 0.07 * sin(up * 0.035 - clock * 1.7) * sin(up * 0.011 + clock * 0.6);
	float top = 1.0 - smoothstep(0.35, 1.0, up / height);
	ALBEDO = tint * power * shape * waver * top * shine * exp(-length(VERTEX) * murk);
}
