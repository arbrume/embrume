// The photographed covers of the ground, shared by the hills and the cave.
uniform sampler2DArray ground_a : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2DArray ground_b : repeat_enable, filter_linear_mipmap_anisotropic;
uniform float tile_size[16];

// The layers of `tools/ground.py`.
const int SAND = 0, WET_SAND = 1, PEBBLES = 2, GRASS = 3, DRY_GRASS = 4, NEEDLES = 5, LEAVES = 6, MOSS = 7,
		DARK_LITTER = 8, GREY_ROCK = 9, CLIFF = 10, SCREE = 11, RED_EARTH = 12, MUD = 13, SNOW = 14, SEA_ROCK = 15;

struct Surface {
	vec3 color;
	float height;
	vec2 normal;
	float rough;
	float ao;
};

Surface read_layer(int layer, vec2 at, float away) {
	vec2 uv = at / tile_size[layer];
	// Where a tile covers few pixels its rows would show as stripes: there only its mean is left.
	float fine = smoothstep(0.05, 0.25, max(length(dFdx(uv)), length(dFdy(uv))));
	vec4 a = mix(texture(ground_a, vec3(uv, float(layer))), textureLod(ground_a, vec3(uv, float(layer)), 12.0), fine);
	vec4 b = texture(ground_b, vec3(uv, float(layer)));
	// A second reading, larger and turned, hides the repetition from afar.
	vec2 wide = mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8)) * uv * 0.137;
	float coarse = smoothstep(0.05, 0.25, max(length(dFdx(wide)), length(dFdy(wide))));
	vec4 a2 = mix(texture(ground_a, vec3(wide, float(layer))), textureLod(ground_a, vec3(wide, float(layer)), 12.0), coarse);
	float far = 0.25 + 0.45 * smoothstep(15.0, 120.0, away);
	Surface s;
	s.color = mix(a.rgb, a2.rgb, far);
	s.height = mix(a.a, a2.a, far * 0.5);
	s.normal = (b.xy * 2.0 - 1.0) * (1.0 - 0.6 * smoothstep(20.0, 200.0, away));
	s.rough = b.b;
	s.ao = b.a;
	return s;
}

// Blends by height, so that sand fills the gaps between stones first.
Surface over(Surface low, Surface high, float share) {
	float a = low.height + 1.0 - share * 2.0, b = high.height + share * 2.0 - 1.0;
	float w = clamp((b - a) / 0.35 + 0.5, 0.0, 1.0);
	w = share <= 0.001 ? 0.0 : share >= 0.999 ? 1.0 : w;
	return Surface(mix(low.color, high.color, w), mix(low.height, high.height, w), mix(low.normal, high.normal, w),
			mix(low.rough, high.rough, w), mix(low.ao, high.ao, w));
}
