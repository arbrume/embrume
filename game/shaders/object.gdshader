// Made and gathered things: logs, tools, shelters, hulls. Like the plants, they stand in the
// shade of the canopy and of the clouds.
shader_type spatial;
render_mode cull_disabled;
#include "res://shaders/land.gdshaderinc"

uniform sampler2D albedo_map : source_color, filter_linear_mipmap_anisotropic, hint_default_white;
uniform sampler2D normal_map : filter_linear_mipmap_anisotropic, hint_normal;
uniform sampler2D rough_map : filter_linear_mipmap, hint_default_white;
uniform vec3 base_color = vec3(1.0);
uniform float base_roughness = 1.0;
uniform vec2 repeat = vec2(1.0);
uniform bool vertex_colors = false;
// Hair and lashes: what is more transparent than this is not there.
uniform float cutoff = 0.0;

varying vec3 world;
varying float open_sky;
// How much of the sky the leaves above leave free, 1 in the cave.
varying float leaves;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	MODELVIEW_MATRIX[3].xyz -= VIEW_MATRIX[1].xyz * sinking(world.xz);
	float roof = textureLod(ground_map, on_map(world.xz), 0.0).b;
	open_sky = world.y > 0.0 ? 0.15 + 0.85 * roof * roof : 1.0;
	float day = daylight(world);
	leaves = mix(1.0, open_sky, min(2.0 * day, 1.0));
	open_sky *= day;
}

void fragment() {
	vec2 uv = UV * repeat;
	vec4 texel = texture(albedo_map, uv);
	if (texel.a < cutoff) {
		discard;
	}
	vec3 color = texel.rgb * base_color;
	ALBEDO = color * (vertex_colors ? COLOR.rgb : vec3(1.0)) * (1.0 - 0.35 * wetness * min(4.0 * open_sky, 1.0));
	ROUGHNESS = texture(rough_map, uv).r * base_roughness * (1.0 - 0.45 * wetness * min(4.0 * open_sky, 1.0));
	NORMAL_MAP = texture(normal_map, uv).rgb;
	SPECULAR = 0.3 * open_sky;
	ALBEDO *= under_leaves(leaves);
	AO = open_sky;
	AO_LIGHT_AFFECT = 0.0;
	if (!FRONT_FACING) {
		NORMAL = -normalize(cross(dFdx(VERTEX), dFdy(VERTEX)));
	}
}

void light() {
	vec3 lit = ATTENUATION * LIGHT_COLOR / PI * (LIGHT_IS_DIRECTIONAL ? cloud_light(world) * sun_in_cave(world) : 1.0);
	DIFFUSE_LIGHT += lit * clamp(dot(NORMAL, LIGHT), 0.0, 1.0);
	float gloss = exp2(8.0 * (1.0 - ROUGHNESS));
	float facing = clamp(dot(NORMAL, normalize(LIGHT + VIEW)), 0.0, 1.0);
	SPECULAR_LIGHT += lit * 0.04 * (gloss + 8.0) * 0.125 * pow(facing, gloss) * step(0.0, dot(NORMAL, LIGHT));
}
