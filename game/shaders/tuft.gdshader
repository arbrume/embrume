shader_type spatial;
render_mode cull_disabled, diffuse_burley;
#include "res://shaders/thing.gdshaderinc"

void vertex() {
	// In the shadow pass the camera is that of the sun: no fading by distance there.
	range = IN_SHADOW_PASS ? vec2(0.0) : INSTANCE_CUSTOM.zw;
	variety = INSTANCE_CUSTOM.xy;
	vec3 foot = MODEL_MATRIX[3].xyz;
	world = settle((MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz, MODEL_MATRIX);
	if (!IN_SHADOW_PASS) {
		sunny = cloud_light(foot);
		float roof = textureLod(ground_map, foot.xz / WORLD + 0.5, 0.0).b;
		open_sky = 0.12 + 0.88 * roof * roof;
	}
	VERTEX = (inverse(MODEL_MATRIX) * vec4(world, 1.0)).xyz;
	MODELVIEW_MATRIX[3].xyz -= VIEW_MATRIX[1].xyz * sinking(world.xz);
}

void fragment() {
	vec4 texel = texture(albedo_map, UV);
	if ((cutoff > 0.0 && texel.a < cutoff) || faded(range, world, CAMERA_POSITION_WORLD, FRAGCOORD.xy)) {
		discard;
	}
	ALBEDO = texel.rgb * base_color * COLOR.rgb * mix(0.88, 1.10, variety.x) * (1.0 - 0.25 * wetness) * under_leaves(open_sky);
	ROUGHNESS = base_roughness;
	AO = open_sky;
	SPECULAR = 0.0;
	BACKLIGHT = ALBEDO * vec3(0.9, 1.0, 0.4) * 0.5;
}

void light() {
	float n = clamp(dot(NORMAL, LIGHT), 0.0, 1.0);
	float through = LIGHT_IS_DIRECTIONAL ? sunny : 1.0;
	DIFFUSE_LIGHT += (0.1 + 0.9 * n) * ATTENUATION * LIGHT_COLOR / PI * through;
}
