// Places of the directions of the sky on the panorama of the clouds.
#include "res://shaders/horizon.gdshaderinc"

// The lowest direction shown: from a mountain, the curved horizon lies below the level of the eye.
const float LOWEST = -0.15;

vec3 from_panorama(vec2 uv) {
	float turn = uv.x * TAU, up = mix(LOWEST, PI * 0.5, uv.y);
	return vec3(cos(turn) * cos(up), sin(up), sin(turn) * cos(up));
}

vec2 to_panorama(vec3 dir) {
	return vec2(atan(dir.z, dir.x) / TAU, (asin(clamp(dir.y, -1.0, 1.0)) - LOWEST) / (PI * 0.5 - LOWEST));
}

// Way along a direction to a layer that hangs `above` the eye and bends down with the world.
float way_to_layer(vec3 dir, float above) {
	return 2.0 * above / max(dir.y + sqrt(dir.y * dir.y + 4.0 * horizon.w * dot(dir.xz, dir.xz) * above), 0.0001);
}
