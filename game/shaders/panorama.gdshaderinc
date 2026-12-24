// Places of the directions above the horizon on the panorama of the clouds.
vec3 from_panorama(vec2 uv) {
	float turn = uv.x * TAU, up = uv.y * PI * 0.5;
	return vec3(cos(turn) * cos(up), sin(up), sin(turn) * cos(up));
}

vec2 to_panorama(vec3 dir) {
	return vec2(atan(dir.z, dir.x) / TAU, asin(clamp(dir.y, 0.0, 1.0)) / (PI * 0.5));
}
