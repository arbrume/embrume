shader_type spatial;
render_mode cull_disabled, depth_draw_always;
#include "res://shaders/land.gdshaderinc"

uniform sampler2D screen : hint_screen_texture, repeat_disable, filter_linear_mipmap;
uniform sampler2D depth_texture : hint_depth_texture, repeat_disable, filter_nearest;
uniform sampler2D ripples : repeat_enable, filter_linear_mipmap_anisotropic;

void vertex() {
	MODELVIEW_MATRIX[3].xyz -= VIEW_MATRIX[1].xyz * sinking((MODEL_MATRIX * vec4(VERTEX, 1.0)).xz);
}

void fragment() {
	float fall = UV2.x;
	float speed = 0.5 + 2.2 * sqrt(fall);
	vec2 at = vec2(UV.x * UV2.y, UV.y);
	vec2 r = texture(ripples, at / 1.9 - vec2(0.0, clock * speed / 1.9)).xy + texture(ripples, at.yx / 0.9 - vec2(clock * speed / 0.9, 0.1)).xy - 1.0;
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(vec3(-r.x * 0.35, 1.0, -r.y * 0.35)), 0.0)).xyz);
	float raw = texture(depth_texture, SCREEN_UV).r;
	vec4 p = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, raw, 1.0);
	float way = max(-p.z / p.w + VERTEX.z, 0.0);
	vec3 bottom = texture(screen, SCREEN_UV + r * 0.02 * clamp(way * 2.0, 0.0, 1.0)).rgb;
	vec3 passed = exp(-vec3(0.9, 0.42, 0.55) * way * 1.6);
	float white = smoothstep(0.14, 0.7, fall) * smoothstep(0.52, 0.80, fractal(vec2(at.x * 3.0, at.y * 0.8 - clock * speed) * 1.4));
	float f = 0.02 + 0.98 * pow(1.0 - clamp(dot(VIEW, NORMAL), 0.0, 1.0), 5.0);
	ALBEDO = vec3(0.8) * white;
	EMISSION = (bottom * passed + vec3(0.006, 0.012, 0.008) * (1.0 - passed) * smoothstep(-0.05, 0.3, sun.y)) * (1.0 - f) * (1.0 - white);
	ROUGHNESS = mix(0.08, 0.8, white);
	SPECULAR = 0.25;
	ALPHA = smoothstep(0.0, 0.06, way);
	float roof = texture(ground_map, (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xz / WORLD + 0.5).b;
	AO = 0.15 + 0.85 * roof * roof;
	AO_LIGHT_AFFECT = 0.0;
}
