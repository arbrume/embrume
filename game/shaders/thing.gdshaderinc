// What rocks, stumps, fallen trunks and mushrooms share with the tufts of moss on them.
#include "res://shaders/plant.gdshaderinc"

uniform sampler2D albedo_map : source_color, repeat_enable, filter_linear_mipmap_anisotropic, hint_default_white;
uniform sampler2D normal_map : repeat_enable, filter_linear_mipmap_anisotropic, hint_default_white;
uniform vec3 base_color = vec3(1.0);
uniform float base_roughness = 0.9;
uniform float cutoff = 0.0;
uniform bool has_normal = false;

varying flat vec2 range;
varying flat vec2 variety;
varying vec3 world;
varying flat float sunny;
varying flat float open_sky;

// Whether a pixel is left out while its level fades.
bool faded(vec2 ends, vec3 at, vec3 eye, vec2 pixel) {
	return ends.y > 0.0 && level_share(distance(eye.xz, at.xz), ends) <= moving_noise(pixel, frame);
}
