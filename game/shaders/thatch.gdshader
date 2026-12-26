// Straw laid in courses on roofs and beds: UV is in meters, x along the straws (halved), y across.
shader_type spatial;
#include "res://shaders/land.gdshaderinc"

// Straw that a storm has torn away, from 0 to 1.
instance uniform float wear = 0.0;

varying vec3 world;
varying float open_sky;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	MODELVIEW_MATRIX[3].xyz -= VIEW_MATRIX[1].xyz * sinking(world.xz);
	float roof = textureLod(ground_map, on_map(world.xz), 0.0).b;
	open_sky = 0.15 + 0.85 * roof * roof;
}

void fragment() {
	if (wear > 0.0 && value_noise(world.xz * 3.1 + 7.0) * 0.65 + value_noise(world.xz * 13.0) * 0.35 < wear * 0.75) {
		discard;
	}
	// Straws a few millimeters wide lie nearly side by side, in bundles that a hand can hold.
	float along = UV.x * 2.0;
	float across = UV.y + 0.03 * (value_noise(vec2(along * 1.7, UV.y * 9.0)) - 0.5);
	float straw = floor(across * 190.0);
	float piece = floor(along * 2.2 + hash12(vec2(straw, 3.0)) * 5.0);
	float shade = hash12(vec2(straw, piece));
	float bundle = value_noise(vec2(across * 13.0, along * 1.3));
	float streak = value_noise(vec2(across * 48.0, along * 1.1));
	// Far away the straws are finer than a pixel, and only their mean is seen.
	float fine = 1.0 - smoothstep(0.25, 0.9, fwidth(across * 190.0));
	float side = (fract(across * 190.0) - 0.5) * fine;
	vec3 color = mix(vec3(0.17, 0.115, 0.055), vec3(0.50, 0.38, 0.20), mix(0.5, shade, fine) * 0.5 + streak * 0.7 + bundle * 0.5 - 0.38) * 0.8;
	color *= mix(1.0, 1.0 - 1.3 * side * side, fine);
	ALBEDO = color * (1.0 - 0.45 * wetness) * under_leaves(open_sky);
	NORMAL_MAP = vec3(0.5, 0.5 + side * 0.7, 1.0);
	ROUGHNESS = mix(0.95, 0.6, wetness);
	SPECULAR = 0.2 * open_sky;
	AO = open_sky;
	AO_LIGHT_AFFECT = 0.0;
	// The sky has no light below the horizon, but the ground under a roof throws some back.
	vec3 up = (VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz;
	NORMAL = normalize(NORMAL - up * min(dot(NORMAL, up) + 0.1, 0.0));
}
