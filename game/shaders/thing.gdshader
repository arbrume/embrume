shader_type spatial;
render_mode cull_back, diffuse_burley;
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
	if (faded(range, world, CAMERA_POSITION_WORLD, FRAGCOORD.xy)) {
		discard;
	}
	vec3 color = texture(albedo_map, UV).rgb * base_color * COLOR.rgb * mix(0.88, 1.10, variety.x);
	if (has_normal) {
		// Tangent frame from the screen-space derivatives (Mikkelsen 2010).
		vec3 dp1 = dFdx(VERTEX), dp2 = dFdy(VERTEX);
		vec2 du1 = dFdx(UV), du2 = dFdy(UV);
		vec3 p1 = cross(NORMAL, dp1), p2 = cross(dp2, NORMAL);
		vec3 t = p2 * du1.x + p1 * du2.x, b = p2 * du1.y + p1 * du2.y;
		float s = inversesqrt(max(max(dot(t, t), dot(b, b)), 1e-20));
		vec3 n = texture(normal_map, UV).xyz * 2.0 - 1.0;
		NORMAL = normalize(-t * s * n.x + b * s * n.y + NORMAL * max(n.z, 0.05));
	}
	ALBEDO = color * (1.0 - 0.45 * wetness) * under_leaves(open_sky);
	ROUGHNESS = mix(base_roughness, 0.35, wetness * 0.7);
	AO = open_sky;
	SPECULAR = mix(0.10, 0.35, wetness) * open_sky;
}

void light() {
	float n = clamp(dot(NORMAL, LIGHT), 0.0, 1.0);
	DIFFUSE_LIGHT += n * ATTENUATION * LIGHT_COLOR / PI * (LIGHT_IS_DIRECTIONAL ? sunny : 1.0);
}
