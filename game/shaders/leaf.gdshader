shader_type spatial;
render_mode cull_disabled;
#include "res://shaders/plant.gdshaderinc"

uniform sampler2D albedo_map : source_color, repeat_disable, filter_linear_mipmap_anisotropic, hint_default_white;
uniform sampler2D normal_map : repeat_disable, filter_linear_mipmap_anisotropic, hint_default_white;
uniform vec3 base_color = vec3(1.0);
uniform float base_roughness = 0.7;
uniform float cutoff = 0.5;
uniform bool has_normal = false;

varying flat vec2 range;
varying flat vec2 variety;
varying vec3 world;
varying flat float sunny;
varying float open_sky;

void vertex() {
	// In the shadow pass the camera is that of the sun: no fading by distance there.
	range = IN_SHADOW_PASS ? vec2(0.0) : INSTANCE_CUSTOM.zw;
	variety = INSTANCE_CUSTOM.xy;
	vec3 foot = MODEL_MATRIX[3].xyz;
	vec3 at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float above = at.y - foot.y;
	at = settle(at, MODEL_MATRIX);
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
	vec4 texel = texture(albedo_map, UV);
	float away = distance(CAMERA_POSITION_WORLD.xz, world.xz);
	if ((cutoff > 0.0 && texel.a < cutoff) || (range.y > 0.0 && level_share(away, range) <= moving_noise(FRAGCOORD.xy, frame))) {
		discard;
	}
	// Trees of one species differ a little in hue and in brightness.
	vec3 tint = mix(vec3(0.86, 0.94, 0.90), vec3(1.14, 1.05, 0.92), variety.y) * mix(0.88, 1.12, variety.x);
	ALBEDO = texel.rgb * base_color * COLOR.rgb * tint * (1.0 - 0.18 * wetness);
	ROUGHNESS = mix(base_roughness, 0.45, wetness * 0.6);
	ALBEDO *= under_leaves(open_sky);
	AO = open_sky;
	AO_LIGHT_AFFECT = 0.0;
	// No mirror image of the sky: normals bent with the crown would catch it edge-on.
	SPECULAR = 0.0;
	// A share of the light goes through the blade and leaves it yellower.
	BACKLIGHT = ALBEDO * vec3(0.95, 1.0, 0.45) * 0.75;
}

void light() {
	float through = LIGHT_IS_DIRECTIONAL ? sunny : 1.0;
	float n = dot(NORMAL, LIGHT);
	vec3 lit = ATTENUATION * LIGHT_COLOR / PI * through;
	DIFFUSE_LIGHT += lit * (0.12 + 0.88 * clamp(n, 0.0, 1.0));
	DIFFUSE_LIGHT += lit * BACKLIGHT / max(ALBEDO, vec3(0.001)) * clamp(-n, 0.0, 1.0) * 0.7;
	vec3 h = normalize(LIGHT + VIEW);
	float gloss = exp2(8.0 * (1.0 - ROUGHNESS));
	SPECULAR_LIGHT += lit * 0.022 * (gloss + 8.0) * 0.125 * pow(clamp(dot(NORMAL, h), 0.0, 1.0), gloss) * step(0.0, n);
}
