shader_type canvas_item;
// The chart: what was not seen yet is blank paper.
uniform sampler2D explored : filter_linear;

void fragment() {
	vec3 paper = vec3(0.80, 0.74, 0.61) * (0.96 + 0.04 * sin(UV.x * 90.0) * sin(UV.y * 70.0));
	vec3 land = texture(TEXTURE, UV).rgb;
	float seen = smoothstep(0.05, 0.6, texture(explored, UV).r);
	float edge = min(min(2.0 * UV.x, UV.y), min(2.0 - 2.0 * UV.x, 1.0 - UV.y));
	COLOR = vec4(mix(paper, mix(paper, land, 0.86), seen) * smoothstep(0.0, 0.006, edge), 1.0);
}
