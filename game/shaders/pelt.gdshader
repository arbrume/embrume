// The coat of a bear: skin at `shell` 0, and above it thin layers that keep only the hairs.
// COLOR tells the regions (`tools/bear.py`), UV and UV2.x the place on the animal at rest.
shader_type spatial;
#include "res://shaders/land.gdshaderinc"

uniform vec3 coat : source_color = vec3(0.075, 0.062, 0.055);
uniform vec3 tips : source_color = vec3(0.16, 0.12, 0.09);
uniform vec3 muzzle : source_color = vec3(0.42, 0.29, 0.18);
uniform vec3 legs : source_color = vec3(0.05, 0.042, 0.04);
// Height of this layer from 0 to 1, and the longest hair in meters of the model.
uniform float shell = 0.0;
uniform float hair = 0.042;
// Old wounds without hair: two ends each on the animal at rest, w the width; none with width 0.
uniform vec4 scar_from[5];
uniform vec4 scar_to[5];
uniform float grey = 0.0;
// Dark spots over the back and flanks.
uniform float spots = 0.0;

varying float open_sky;
// How much of the sky the leaves above leave free, 1 in the cave.
varying float leaves;
varying vec3 lie;
varying vec3 rest;
varying float hairy;
varying float eye;
varying vec3 world;

float scars(vec3 p) {
	float bald = 0.0;
	for (int k = 0; k < 5; k++) {
		vec3 way = scar_to[k].xyz - scar_from[k].xyz;
		float t = clamp(dot(p - scar_from[k].xyz, way) / max(dot(way, way), 1e-5), 0.0, 1.0);
		float off = distance(p, scar_from[k].xyz + way * t) + 0.012 * (value_noise(p.yz * 60.0) - 0.5);
		float wide = scar_from[k].w * (1.0 - 0.7 * abs(2.0 * t - 1.0));
		bald = max(bald, 1.0 - smoothstep(wide * 0.6, wide + 0.001, off));
	}
	return bald;
}

float cell(vec3 p) {
	p = fract(p * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yxz + 33.33);
	return fract((p.x + p.y) * p.z);
}

void vertex() {
	rest = vec3(UV2.x, UV.x, UV.y);
	// Hair lies backwards on the back, down on flanks and legs.
	float down = smoothstep(0.75, 0.45, rest.y);
	vec3 way = normalize(vec3(sign(rest.x) * 0.15, -0.35 - 0.9 * down, 1.0 - 0.8 * down));
	way = normalize(way - NORMAL * dot(way, NORMAL) + vec3(0.0, 0.0001, 0.0));
	float tuft = 0.9 + 0.2 * value_noise(rest.zy * 13.0 + rest.x * 5.0);
	float reach = hair * 1.6 * COLOR.g * tuft;
	VERTEX += (NORMAL * shell * 0.72 + way * shell * shell * 0.85) * reach;
	lie = normalize(NORMAL * (1.0 - 0.75 * shell) + way * (0.25 + shell));
	// The layers cast no shadow of their own.
	if (IN_SHADOW_PASS && shell > 0.0) {
		VERTEX = vec3(0.0);
	}
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float roof = textureLod(ground_map, on_map(world.xz), 0.0).b;
	open_sky = 0.15 + 0.85 * roof * roof;
	float day = daylight(world);
	leaves = mix(1.0, open_sky, min(2.0 * day, 1.0));
	open_sky *= day;
	MODELVIEW_MATRIX[3].xyz -= VIEW_MATRIX[1].xyz * sinking(world.xz);
	lie = normalize((VIEW_MATRIX * MODEL_MATRIX * vec4(lie, 0.0)).xyz);
}

void fragment() {
	float kind = COLOR.a;
	float bald = scars(rest);
	float fur = (1.0 - step(0.1, kind)) * (1.0 - bald);
	// Hairs grow thicker with the distance, so that they do not flicker.
	float fine = max(length(fwidth(rest)) * 0.8, 0.0024);
	fine = 0.0024 * exp2(ceil(log2(fine / 0.0024)));
	vec3 at = rest / fine;
	vec3 root = floor(at);
	float strand = cell(root);
	// Measured along the skin, wherever it cuts the grid, else hairs fail in bands; and off the middle, else they stand in rows.
	vec3 skin = normalize(cross(dFdx(rest), dFdy(rest)) + vec3(0.0, 1e-9, 0.0));
	vec3 off = fract(at) - 0.5 - 0.5 * (vec3(cell(root + 17.0), cell(root + 31.0), cell(root + 53.0)) - 0.5);
	float round_off = length(off - skin * dot(off, skin));
	if (shell > 0.0 && (fur < 0.5 || COLOR.g < 0.02 || strand < shell * 0.92 || round_off > 1.05 - 0.55 * shell)) {
		discard;
	}
	float patch_of = fractal(rest.zy * 7.0 + rest.x * 3.0);
	vec3 color = mix(coat, legs, COLOR.b);
	color = mix(color, mix(tips, tips * 1.3, patch_of), smoothstep(0.35, 1.0, shell) * (0.5 + 0.2 * patch_of) * (1.0 - 0.7 * COLOR.b));
	color = mix(color, vec3(0.30, 0.28, 0.26), grey * smoothstep(0.35, 0.75, patch_of) * smoothstep(0.4, 1.0, shell) * smoothstep(0.55, 0.8, rest.y));
	float spot = smoothstep(0.62, 0.72, value_noise(rest.zy * vec2(17.0, 21.0) + rest.x * 9.0)) * smoothstep(0.45, 0.62, rest.y);
	color *= 1.0 - 0.6 * spots * spot;
	color = mix(color, muzzle * (0.75 + 0.5 * strand), COLOR.r);
	color *= mix(0.86, 1.0, shell > 0.0 || COLOR.g < 0.2 ? max(shell, 1.0 - smoothstep(0.0, 0.2, COLOR.g)) : 0.0) * (0.83 + 0.34 * strand);
	color = mix(color, vec3(0.52, 0.36, 0.31) * (0.8 + 0.4 * patch_of), bald * (1.0 - step(0.1, kind)));
	float gloss = 0.55;
	if (kind > 0.9) {
		color = vec3(0.26, 0.07, 0.07);
		gloss = 0.3;
	} else if (kind > 0.7) {
		color = vec3(0.72, 0.66, 0.50);
		gloss = 0.3;
	} else if (kind > 0.5) {
		color = vec3(0.07, 0.06, 0.05);
		gloss = 0.4;
	} else if (kind > 0.3) {
		color = vec3(0.045, 0.022, 0.01);
		gloss = 0.05;
	} else if (kind > 0.1) {
		color = vec3(0.03, 0.028, 0.028);
		gloss = 0.32;
	}
	hairy = fur;
	eye = step(0.3, kind) * step(kind, 0.5);
	ALBEDO = color * (1.0 - 0.35 * wetness * fur) * under_leaves(leaves);
	ROUGHNESS = mix(gloss, 0.62 - 0.22 * wetness, fur);
	SPECULAR = mix(0.5, 0.0, fur) * open_sky;
	METALLIC = 0.0;
	AO = open_sky * mix(0.6, 1.0, shell);
	AO_LIGHT_AFFECT = 0.0;
}

// Light on hair: it runs along the hairs, in a narrow band off their surface and a wide one through them.
void light() {
	float facing = dot(NORMAL, LIGHT);
	vec3 come = LIGHT_COLOR * ATTENUATION / PI * (LIGHT_IS_DIRECTIONAL ? cloud_light(world) : 1.0);
	if (hairy > 0.5) {
		vec3 way = normalize(lie);
		float along = dot(way, LIGHT);
		float across = sqrt(max(1.0 - along * along, 0.0));
		float lit = smoothstep(-0.25, 0.6, facing);
		DIFFUSE_LIGHT += come * lit * across;
		vec3 middle = normalize(LIGHT + VIEW);
		float a = dot(way, middle);
		float band = sqrt(max(1.0 - a * a, 0.0));
		SPECULAR_LIGHT += come * lit * open_sky * (0.11 * pow(band, 90.0) + 0.050 * pow(band, 14.0)) * (0.4 + 0.6 * shell);
	} else {
		DIFFUSE_LIGHT += come * clamp(facing, 0.0, 1.0);
		float a = max(1.0 - ROUGHNESS, 0.05);
		float band = pow(clamp(dot(NORMAL, normalize(LIGHT + VIEW)), 0.0, 1.0), exp2(2.0 + 8.0 * a));
		SPECULAR_LIGHT += come * step(0.0, facing) * band * 0.35 * a * (1.0 + 6.0 * a);
		// The back of an eye throws the light of a torch to where it comes from.
		float back = LIGHT_IS_DIRECTIONAL ? 0.0 : smoothstep(0.72, 0.98, dot(LIGHT, VIEW));
		DIFFUSE_LIGHT += eye * back * ATTENUATION * LIGHT_COLOR * vec3(4.0, 5.0, 1.8) * smoothstep(0.62, 0.95, dot(NORMAL, VIEW));
	}
}
