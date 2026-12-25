shader_type canvas_item;
// What the body feels, at the edges of the picture: red where a blow came from, dark red while
// little health is left, white in the cold.
uniform float pain = 0.0;
uniform vec2 side = vec2(0.0);
uniform float low = 0.0;
uniform float cold = 0.0;

float dice(vec2 p) {
	return fract(sin(dot(floor(p), vec2(12.9898, 78.233))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(dice(p), dice(p + vec2(1, 0)), f.x), mix(dice(p + vec2(0, 1)), dice(p + vec2(1, 1)), f.x), f.y);
}

void fragment() {
	vec2 at = UV * 2.0 - 1.0;
	float edge = length(at * vec2(0.80, 0.86));
	float toward = dot(side, side) > 0.01 ? 0.55 + 0.75 * dot(normalize(at + 0.0001), side) : 0.9;
	float red = pain * smoothstep(0.25, 1.0, edge) * clamp(toward, 0.12, 1.3);
	red = max(red, low * smoothstep(0.55, 1.25, edge) * 0.65);
	float frost = noise(UV * vec2(64.0, 36.0)) * 0.6 + noise(UV * vec2(190.0, 107.0)) * 0.4;
	frost = cold * smoothstep(0.75, 1.3, edge + 0.35 * (frost - 0.5)) * 0.55;
	float all = clamp(red + frost, 0.0, 0.92);
	COLOR = vec4(mix(vec3(0.28, 0.01, 0.01), vec3(0.80, 0.88, 0.94), frost / max(red + frost, 0.0001)), all);
}
