// What a builder is about to place.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_opaque, cull_back;
#include "res://shaders/horizon.gdshaderinc"

uniform vec3 tint : source_color = vec3(0.5, 0.8, 1.0);

void vertex() {
	MODELVIEW_MATRIX[3].xyz -= VIEW_MATRIX[1].xyz * sinking((MODEL_MATRIX * vec4(VERTEX, 1.0)).xz);
}

void fragment() {
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.0);
	// The picture is exposed for the light of the day: the ghost follows what lies behind it.
	ALBEDO = tint * mix(0.18, 0.6, rim);
	ALPHA = mix(0.42, 0.85, rim);
}
