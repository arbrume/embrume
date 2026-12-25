shader_type spatial;
render_mode cull_back, diffuse_burley;
#include "res://shaders/plant.gdshaderinc"

uniform sampler2D albedo_map : source_color, repeat_enable, filter_linear_mipmap_anisotropic, hint_default_white;
uniform sampler2D normal_map : repeat_enable, filter_linear_mipmap_anisotropic, hint_default_white;
uniform vec3 base_color = vec3(1.0);
uniform float base_roughness = 0.9;
uniform float cutoff = 0.0;
uniform bool has_normal = false;

varying flat vec2 range;
varying vec3 world;
varying flat float sunny;
varying float open_sky;
varying float above;
varying flat float moist;
// Place on the bark, of its own for every plant, that the wind does not move.
varying vec2 still;

// Offset of the bark texture in a patch.
vec2 lay(float patch) {
	return vec2(hash12(vec2(patch, 3.0)), hash12(vec2(patch, 7.0)));
}

void vertex() {
	// In the shadow pass the camera is that of the sun: no fading by distance there.
	range = IN_SHADOW_PASS ? vec2(0.0) : INSTANCE_CUSTOM.zw;
	vec3 foot = MODEL_MATRIX[3].xyz;
	vec3 at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	above = at.y - foot.y;
	moist = smoothstep(0.38, 0.62, textureLod(ground_map, foot.xz / WORLD + 0.5, 0.0).g);
	at = settle(at, MODEL_MATRIX);
	vec3 rest = at - foot;
	still = vec2(dot(rest.xz, vec2(1.7, 1.1)), rest.y) + 40.0 * hash12(foot.xz);
	at = sway(at, foot, CUSTOM0, max(above / max(CUSTOM0.x, 0.05), 1.0), INSTANCE_CUSTOM.x);
	world = at;
	if (!IN_SHADOW_PASS) {
		sunny = cloud_light(foot);
		// The light that reaches this height under the canopy.
		float roof = textureLod(ground_map, foot.xz / WORLD + 0.5, 0.0).b;
		open_sky = mix(0.12 + 0.88 * roof * roof, 1.0, smoothstep(0.35, 0.95, CUSTOM0.x) * smoothstep(4.0, 14.0, at.y - foot.y));
	}
	VERTEX = (inverse(MODEL_MATRIX) * vec4(at, 1.0)).xyz;
	MODELVIEW_MATRIX[3].xyz -= VIEW_MATRIX[1].xyz * sinking(world.xz);
}

void fragment() {
	float away = distance(CAMERA_POSITION_WORLD.xz, world.xz);
	if (range.y > 0.0 && level_share(away, range) <= moving_noise(FRAGCOORD.xy, frame)) {
		discard;
	}
	// Each patch of the trunk lays the texture elsewhere, which hides that it repeats.
	float k = value_noise(still * vec2(2.3, 1.2)) * 8.0;
	vec2 uv_a = UV + lay(floor(k)), uv_b = UV + lay(floor(k) + 1.0), dx = dFdx(UV), dy = dFdy(UV);
	float second = smoothstep(0.35, 0.65, fract(k));
	vec3 color = mix(textureGrad(albedo_map, uv_a, dx, dy).rgb, textureGrad(albedo_map, uv_b, dx, dy).rgb, second);
	// The marks of the bark come in patches: elsewhere it shows the mean of its texture.
	float patches = value_noise(still * 1.3) * 0.6 + value_noise(still * vec2(5.0, 2.3)) * 0.4;
	color = mix(textureLod(albedo_map, UV, 6.0).rgb, color, smoothstep(0.30, 0.62, patches) * 0.9 + 0.1);
	color *= base_color * COLOR.rgb;
	// Water runs leave dark streaks, lichens pale spots.
	float bent = still.x + 0.22 * value_noise(still * vec2(1.3, 1.9) + 140.0) + 0.05 * value_noise(still * vec2(4.0, 7.0));
	float streak = value_noise(vec2(bent * 9.0, still.y * 0.45) + 17.0);
	streak = mix(streak, 0.6, smoothstep(0.35, 0.6, value_noise(still * vec2(1.1, 0.5) + 83.0)));
	color *= mix(0.80, 1.05, smoothstep(0.05, 0.8, streak)) * mix(0.85, 1.1, patches);
	float lichen = smoothstep(0.66, 0.80, value_noise(still * vec2(4.0, 3.0) + 60.0)) * smoothstep(0.35, 0.65, value_noise(still * 0.5 + 31.0));
	color = mix(color, vec3(0.17, 0.19, 0.12), lichen * 0.55);
	if (has_normal) {
		// Tangent frame from the screen-space derivatives (Mikkelsen 2010).
		vec3 dp1 = dFdx(VERTEX), dp2 = dFdy(VERTEX);
		vec2 du1 = dFdx(UV), du2 = dFdy(UV);
		vec3 p1 = cross(NORMAL, dp1), p2 = cross(dp2, NORMAL);
		vec3 t = p2 * du1.x + p1 * du2.x, b = p2 * du1.y + p1 * du2.y;
		float s = inversesqrt(max(max(dot(t, t), dot(b, b)), 1e-20));
		vec3 n = mix(textureGrad(normal_map, uv_a, dx, dy).xyz, textureGrad(normal_map, uv_b, dx, dy).xyz, second) * 2.0 - 1.0;
		NORMAL = normalize(-t * s * n.x + b * s * n.y + NORMAL * max(n.z, 0.05));
	}
	// Moss and damp near the ground.
	float damp = smoothstep(1.6, 0.0, above + 1.2 * (patches - 0.5)) * 0.75;
	color = mix(color, color * vec3(0.48, 0.58, 0.30), damp);
	// Cushions of moss where it is moist: over the roots, up the north side, thinner with the height.
	vec3 facing = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz;
	float tufts = value_noise(still * 7.0) * 0.5 + value_noise(still * 38.0) * 0.5;
	float cover = 0.75 * max(facing.y, 0.0) + 0.35 * max(-facing.z, 0.0) + 0.55 * smoothstep(1.1, 0.0, above) - 0.35 * smoothstep(0.8, 5.0, above);
	float moss = moist * smoothstep(0.48, 0.62, cover + 0.6 * (patches - 0.5) + 0.35 * (tufts - 0.5));
	color = mix(color, mix(vec3(0.030, 0.050, 0.010), vec3(0.105, 0.145, 0.030), tufts), moss * 0.92);
	ALBEDO = color * (1.0 - 0.45 * wetness);
	ROUGHNESS = mix(base_roughness, 0.45, wetness * 0.7);
	ALBEDO *= under_leaves(open_sky);
	AO = open_sky;
	SPECULAR = mix(0.02, 0.25, wetness) * open_sky;
}

void light() {
	float n = clamp(dot(NORMAL, LIGHT), 0.0, 1.0);
	float through = LIGHT_IS_DIRECTIONAL ? sunny : 1.0;
	DIFFUSE_LIGHT += n * ATTENUATION * LIGHT_COLOR / PI * through;
}
