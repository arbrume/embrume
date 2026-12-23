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

void vertex() {
	range = INSTANCE_CUSTOM.zw;
	vec3 foot = MODEL_MATRIX[3].xyz;
	vec3 at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	above = at.y - foot.y;
	at = sway(at, foot, CUSTOM0, max(above / max(CUSTOM0.x, 0.05), 1.0), INSTANCE_CUSTOM.x);
	world = at;
	if (!IN_SHADOW_PASS) {
		sunny = cloud_light(foot);
		// The light that reaches this height under the canopy.
		float roof = textureLod(ground_map, foot.xz / WORLD + 0.5, 0.0).b;
		open_sky = mix(0.12 + 0.88 * roof * roof, 1.0, smoothstep(0.35, 0.95, CUSTOM0.x) * smoothstep(4.0, 14.0, at.y - foot.y));
	}
	VERTEX = (inverse(MODEL_MATRIX) * vec4(at, 1.0)).xyz;
}

void fragment() {
	float away = distance(CAMERA_POSITION_WORLD.xz, world.xz);
	if (range.y > 0.0 && level_share(away, range) <= moving_noise(FRAGCOORD.xy, frame)) {
		discard;
	}
	vec3 color = texture(albedo_map, UV).rgb * base_color * COLOR.rgb;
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
	// Moss and damp near the ground.
	float damp = smoothstep(1.2, 0.0, above) * 0.5;
	color = mix(color, color * vec3(0.55, 0.62, 0.42), damp);
	ALBEDO = color * (1.0 - 0.45 * wetness);
	ROUGHNESS = mix(base_roughness, 0.45, wetness * 0.7);
	ALBEDO *= under_leaves(open_sky);
	AO = open_sky;
	SPECULAR = mix(0.02, 0.25, wetness);
}

void light() {
	float n = clamp(dot(NORMAL, LIGHT), 0.0, 1.0);
	float through = LIGHT_IS_DIRECTIONAL ? sunny : 1.0;
	DIFFUSE_LIGHT += n * ATTENUATION * LIGHT_COLOR / PI * through;
}
