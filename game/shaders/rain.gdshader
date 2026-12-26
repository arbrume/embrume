// A drop of rain or a flake of snow.
shader_type spatial;
render_mode cull_disabled;
#include "res://shaders/land.gdshaderinc"

varying float day;

uniform vec4 tint : source_color = vec4(0.75, 0.80, 0.86, 0.20);

void vertex() {
	day = smoothstep(0.35, 0.8, daylight(MODEL_MATRIX[3].xyz));
	// Drops born before the player passed the seam fall on at the copy next to the eye.
	float x = MODEL_MATRIX[3].x - horizon.x;
	MODELVIEW_MATRIX[3].xyz += VIEW_MATRIX[0].xyz * (wrap(x) - x) - VIEW_MATRIX[1].xyz * sinking(MODEL_MATRIX[3].xz);
}

void fragment() {
	ALBEDO = tint.rgb;
	// A drop just before the eye would cross the whole picture.
	ALPHA = tint.a * day * smoothstep(1.0, 4.0, -VERTEX.z);
}
