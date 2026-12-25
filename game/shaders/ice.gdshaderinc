// Bare ice: blue within, whiter where it holds air, in the layers of the snow it was made of.
vec3 bare_ice(vec3 at, vec3 n) {
	float along = abs(n.x) > abs(n.z) ? at.z : at.x;
	float tilt = at.y + 1.6 * value_noise(at.xz / 60.0);
	float layers = value_noise(vec2(tilt * 0.9, 7.0)) * 0.6 + value_noise(vec2(tilt * 3.1, 11.0)) * 0.4;
	// Cracks from top to bottom, and slabs that broke off at different times.
	float slabs = value_noise(vec2(along / 9.0, at.y / 34.0));
	float crack = 1.0 - smoothstep(0.0, 0.06, abs(value_noise(vec2(along / 6.0, at.y / 170.0 + 3.0)) - 0.5));
	vec3 color = mix(vec3(0.15, 0.33, 0.43), vec3(0.45, 0.55, 0.61), clamp(0.55 * layers + 0.6 * slabs, 0.0, 1.0));
	color = mix(color, vec3(0.05, 0.20, 0.30), 0.7 * crack);
	// The sea has worn and soaked the foot.
	color *= mix(vec3(0.45, 0.72, 0.80), vec3(1.0), smoothstep(0.2, 1.6, at.y));
	return color;
}
