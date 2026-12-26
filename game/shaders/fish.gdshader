// A fish: its body waves from the head to the tail as it swims.
shader_type spatial;
render_mode cull_disabled;
#include "res://shaders/land.gdshaderinc"

uniform vec3 back : source_color = vec3(0.2);
uniform vec3 side : source_color = vec3(0.6);
uniform vec3 belly : source_color = vec3(0.9);
uniform vec3 ink : source_color = vec3(0.1);
uniform int mark = 0;
// Length, in meters.
uniform float size = 0.4;
// Beats of the tail so far, and how wide they are.
instance uniform float beat = 0.0;
instance uniform float effort = 0.5;

varying vec3 world;

void vertex() {
	float t = VERTEX.z / size + 0.5;
	float swing = (0.02 + 0.13 * t * t) * effort * size;
	VERTEX.x += swing * sin(beat * 6.2832 - t * 5.0);
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	MODELVIEW_MATRIX[3].xyz -= VIEW_MATRIX[1].xyz * sinking(world.xz);
}

void fragment() {
	float up = UV.y;
	float wander = (fractal(UV * vec2(9.0, 2.5)) - 0.5) * 0.3;
	vec3 color = mix(belly, side, smoothstep(-0.75, -0.15, up + wander));
	color = mix(color, back, smoothstep(0.15, 0.75, up + wander));
	vec2 grid = vec2(UV.x * 26.0, up * 4.5);
	if (mark == 1) {
		vec2 cell = floor(grid);
		vec2 off = fract(grid) - 0.3 - 0.4 * vec2(hash12(cell), hash12(cell + 9.0));
		color = mix(color, ink, smoothstep(0.24, 0.15, length(off)) * step(0.35, hash12(cell + 3.0)) * smoothstep(-0.35, 0.05, up) * 0.85);
	} else if (mark == 2) {
		float bar = sin((UV.x + 0.03 * sin(up * 7.0)) * 95.0);
		color = mix(color, ink, smoothstep(0.1, 0.5, bar) * smoothstep(0.05, 0.3, up) * 0.9);
	} else if (mark == 3) {
		color = mix(color, ink, smoothstep(0.24, 0.10, abs(up - 0.08)) * 0.85);
	} else if (mark == 4) {
		vec2 scale = grid * vec2(1.6, 1.6);
		scale.x += 0.5 * mod(floor(scale.y), 2.0);
		color = mix(color, ink, smoothstep(0.36, 0.5, length(fract(scale) - vec2(0.62, 0.5))) * 0.35 * smoothstep(-0.6, 0.0, up));
	}
	// The eye and the edge of the gill.
	vec2 eye = vec2((UV.x - 0.075) * size, (up - 0.25) * size * 0.11);
	float r = length(eye) / size;
	if (UV2.x < 0.5) {
		color = mix(color, vec3(0.80, 0.70, 0.35), smoothstep(0.022, 0.019, r));
		color = mix(color, vec3(0.01), smoothstep(0.014, 0.011, r));
		color *= 1.0 - 0.22 * smoothstep(0.010, 0.0, abs(UV.x - 0.19 + 0.04 * up * up)) * smoothstep(0.9, 0.5, abs(up));
		color *= 1.0 - 0.6 * smoothstep(0.012, 0.0, abs(up + 0.18 + UV.x * 2.0)) * smoothstep(0.07, 0.05, UV.x);
	} else {
		color = mix(mix(side, back, 0.45), vec3(0.6), 0.25) * (0.75 + 0.25 * sin(UV.x * 260.0));
	}
	ALBEDO = color * color;
	ROUGHNESS = 0.32;
	SPECULAR = 0.55;
	METALLIC = 0.25 * smoothstep(0.55, 0.8, dot(side, vec3(0.333))) * (1.0 - UV2.x);
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
}
