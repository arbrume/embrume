shader_type spatial;
render_mode cull_disabled, depth_draw_always, specular_schlick_ggx;
#include "res://shaders/land.gdshaderinc"
#include "res://shaders/clipmap.gdshaderinc"

const int WAVES = 60;
// Wave vector, amplitude and phase now (`embrume_world::sea`).
uniform vec4 waves[WAVES];
uniform float significant = 0.5;
uniform bool from_below = false;
uniform sampler2D screen : hint_screen_texture, repeat_disable, filter_linear_mipmap;
uniform sampler2D depth_texture : hint_depth_texture, repeat_disable, filter_nearest;
uniform sampler2D ripples : repeat_enable, filter_linear_mipmap_anisotropic, hint_normal;

// Boats, whose inside holds no sea: world to hull, then length, beam and depth.
const int HULLS = 8;
uniform mat4 hull_frames[HULLS];
uniform vec3 hull_sizes[HULLS];
uniform int hull_count = 0;

// Share of floes in the last channel.
uniform sampler2D canopy_map : filter_linear, repeat_enable;

// Current towards the east, on rows from the north to the south edge of the world.
const int ROWS = 129;
uniform float currents[ROWS];

varying vec2 rest;
varying float lift;
varying vec3 world;

// Tiles per meter of a texture that is laid a whole number of times around the world.
float around(float times) {
	return times / WORLD_WIDTH;
}

float floor_depth(vec2 xz) {
	return -bed_fast(xz);
}

float pack(vec2 xz) {
	return textureLod(canopy_map, on_map(xz), 0.0).a * 1.275;
}

// Depth as the waves feel it: they die down among the floes (`Land::felt_depth`).
float felt_depth(vec2 xz) {
	return max(floor_depth(xz), 0.0) * (1.0 - 0.998 * smoothstep(0.15, 0.7, pack(xz)));
}

// Current over a depth, as `embrume_world::current::at`.
float current_at(float z, float depth) {
	float row = clamp(z / WORLD_DEPTH + 0.5, 0.0, 0.9999) * float(ROWS - 1);
	return mix(currents[int(row)], currents[int(row) + 1], fract(row)) * smoothstep(3.0, 30.0, depth);
}

// Lines of foam that lie along a current and drift with it. Two patterns take turns: each is carried
// for some seconds only, or the lanes of water, which run at different speeds, would tear it.
float drift_lines(vec2 at, float flow) {
	const float SPELL = 26.0;
	float sum = 0.0;
	for (int k = 0; k < 2; k++) {
		float turn = clock / SPELL + 0.5 * float(k);
		float share = fract(turn);
		vec2 from = vec2(hash12(vec2(floor(turn), float(k))), hash12(vec2(float(k) + 5.0, floor(turn)))) * 90.0;
		vec2 place = vec2(at.x - flow * SPELL * (share - 0.5), at.y * 18.0);
		sum += (1.0 - abs(2.0 * share - 1.0)) * fractal_around(place, 46.0, from);
	}
	return sum;
}

// The section of `Shapes.hull`.
bool in_hull(vec3 at) {
	for (int i = 0; i < hull_count; i++) {
		vec3 p = (hull_frames[i] * vec4(at, 1.0)).xyz;
		vec3 size = hull_sizes[i];
		float a = abs(p.z) / (size.x * 0.5);
		if (a < 1.0) {
			float keel = size.z * 0.95 * pow(a, 5.0);
			float rail = size.z * (1.0 + 0.75 * pow(a, 3.0));
			float up = (p.y - keel) / (rail - keel);
			float side = size.y * 0.5 * pow(1.0 - pow(a, 2.6), 0.75) * pow(clamp(up, 0.0, 1.0), 0.29);
			if (up > 0.0 && up < 1.0 && abs(p.x) < side) {
				return true;
			}
		}
	}
	return false;
}

// Height of the breaker that comes in over the shallows before it runs up the sand.
float breaker(vec2 now, float depth) {
	float front = mix(2.2 * run_up + 0.5, 0.0, clamp(now.x / 0.45, 0.0, 1.0));
	float d = depth - front;
	// Steep towards the shore, long behind.
	float shape = exp(-pow(d / (d < 0.0 ? 0.10 : 0.30), 2.0));
	return shape * smoothstep(0.0, 0.2, now.x) * smoothstep(0.52, 0.42, now.x) * now.y;
}

void vertex() {
	rest = clipmap(VERTEX, MODEL_MATRIX[3].xyz);
	float depth = felt_depth(rest);
	float away = distance(CAMERA_POSITION_WORLD.xz, rest);
	vec3 d = vec3(0.0);
	for (int i = 0; i < WAVES; i++) {
		vec4 w = waves[i];
		float k = length(w.xy);
		// Waves shorter than two cells cannot be drawn by this grid.
		float drawn = w.z * tanh(k * depth * 1.6) * smoothstep(0.5, 0.25, k * cell / 6.2832);
		if (drawn > 0.0005) {
			float angle = dot(w.xy, rest) + w.w;
			float s = sin(angle);
			d += vec3(-w.x / k * drawn * s, drawn * cos(angle), -w.y / k * drawn * s);
		}
	}
	lift = 0.0;
	float raw_depth = floor_depth(rest);
	if (raw_depth < 4.0 && away < 600.0) {
		vec2 now = surge(rest);
		lift = swash(now) * smoothstep(3.0 * run_up + 0.6, 0.0, raw_depth) + 0.75 * run_up * breaker(now, raw_depth);
	}
	world = vec3(rest.x + d.x, d.y + lift, rest.y + d.z);
	VERTEX = (inverse(MODEL_MATRIX) * vec4(world, 1.0)).xyz;
	MODELVIEW_MATRIX[3].xyz -= VIEW_MATRIX[1].xyz * sinking(world.xz);
	NORMAL = vec3(0.0, 1.0, 0.0);
}

void fragment() {
	if (covered_by_finer(rest) || in_hull(world)) {
		discard;
	}
	float away = distance(CAMERA_POSITION_WORLD, world);
	float depth = floor_depth(rest);
	float felt = felt_depth(rest);
	float floes = pack(rest);
	// Slope and folding of the surface from every wave the eye can separate.
	vec2 slope = vec2(0.0);
	float fold = 1.0;
	float unseen = 0.0;
	vec3 view = normalize(CAMERA_POSITION_WORLD - sunk(world));
	// The calm sea leans away from the eye as the world curves.
	vec2 lean = (world.xz - horizon.xz) * 2.0 * horizon.w;
	float texel = away * 0.0011 / max(abs(dot(view, normalize(vec3(lean.x, 1.0, lean.y)))), 0.12);
	for (int i = 0; i < WAVES; i++) {
		vec4 w = waves[i];
		float k = length(w.xy);
		float a = w.z * tanh(k * felt * 1.6);
		float seen = smoothstep(0.32, 0.10, k * texel / 6.2832);
		float angle = dot(w.xy, rest) + w.w;
		slope -= w.xy * a * sin(angle) * seen;
		fold -= k * a * cos(angle) * seen;
		unseen += 0.5 * k * k * a * a * (1.0 - seen);
	}
	// Ripples too short for the spectrum, stronger in the wind.
	float breeze = clamp(wind.z / 9.0, 0.12, 1.2) * mix(0.55, 1.15, fractal_around(rest, 140.0, -wind_drift.zw * 0.03));
	vec2 r1 = texture(ripples, rest * around(12136.0) - wind_drift.zw * 0.22).xy * 2.0 - 1.0;
	vec2 r2 = texture(ripples, rest.yx * around(5372.0) - wind_drift.wz * 0.13 + 0.37).xy * 2.0 - 1.0;
	vec2 r3 = texture(ripples, rest * around(1425.0) - wind_drift.zw * 0.05).xy * 2.0 - 1.0;
	float near = exp(-away / 160.0);
	vec2 r4 = texture(ripples, rest.yx * around(462.0) - wind_drift.wz * 0.03 + 0.61).xy * 2.0 - 1.0;
	slope += ((r1 + r2) * 0.24 * near + r3 * 0.20 * exp(-away / 420.0) + r4 * 0.12 * exp(-away / 1100.0)) * breeze;
	slope *= 1.0 - 0.75 * smoothstep(0.1, 0.6, floes);
	vec3 n = normalize(vec3(lean.x - slope.x, 1.0, lean.y - slope.y));
	vec3 view_n = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	bool below = !FRONT_FACING;
	NORMAL = below ? -view_n : view_n;
	unseen += 0.004 + 0.0022 * wind.z * (1.0 - near);
	ROUGHNESS = clamp(sqrt(sqrt(2.0 * unseen)) * 0.62, 0.05, 0.42);
	SPECULAR = 0.255;
	METALLIC = 0.0;
	// Little of the sky shines on the water of a cave.
	AO = crag_sky(rest, crag_at(rest).y);

	// Light that crossed the water: refraction, then absorption along its way (Pope and
	// Fry 1997, with some of the yellow matter of coasts).
	float raw = texture(depth_texture, SCREEN_UV).r;
	vec4 p = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, raw, 1.0);
	float behind = -p.z / p.w + VERTEX.z;
	vec2 bent = SCREEN_UV + view_n.xy * vec2(-1.0, 1.0) * 0.06 * clamp(behind * 0.4, 0.0, 1.0) / (1.0 + away * 0.05);
	float raw2 = texture(depth_texture, bent).r;
	vec4 q = INV_PROJECTION_MATRIX * vec4(bent * 2.0 - 1.0, raw2, 1.0);
	float way = -q.z / q.w + VERTEX.z;
	if (way < 0.0) {
		bent = SCREEN_UV;
		way = behind;
	}
	way = max(way, 0.0);
	float warm = smoothstep(16.0, 25.0, -15.0 + 45.0 * texture(ground_map, on_map(world.xz)).r);
	vec3 absorbed = mix(vec3(0.46, 0.105, 0.115), vec3(0.36, 0.05, 0.032), warm);
	vec3 scattered = mix(vec3(0.004, 0.022, 0.026), vec3(0.003, 0.034, 0.046), warm);
	float down = max(way * view.y, 0.0);
	vec3 passed = exp(-absorbed * (way + down));
	vec3 bottom = texture(screen, bent).rgb;
	float day = smoothstep(-0.08, 0.35, sun.y) * mix(0.35, 1.0, cloud_light(world));
	// Sun shining through the thin crests.
	float crest = max(world.y, 0.0) / max(significant, 0.3);
	float glow = pow(clamp(dot(-view, sun.xyz) * 0.5 + 0.5, 0.0, 1.0), 4.0) * crest;
	vec3 body = scattered * (1.0 + 1.6 * glow) * day * 6.0;

	// Foam where crests fold over and where the waves run up the shore.
	float lace = fractal_around(rest, 1.7, r3 * 0.5) * 0.6 + fractal_around(rest, 0.42, -wind_drift.zw * 0.1) * 0.4;
	float break_line = smoothstep(0.88, 0.55, fold) * smoothstep(6.0, 17.0, wind.z);
	float shore = 0.0;
	if (depth < 4.0) {
		vec2 now = surge(rest);
		float film = lift + depth;
		float rush = smoothstep(0.40, 0.46, now.x) * smoothstep(0.78, 0.60, now.x);
		// The breaker, the lip of the water that runs up, and the lace it leaves on its way back.
		shore = 1.05 * smoothstep(0.25, 0.8, breaker(now, depth));
		shore = max(shore, 1.25 * rush * smoothstep(0.04 + 0.16 * run_up, 0.0, film));
		shore = max(shore, 0.62 * smoothstep(0.42, 0.55, now.x) * smoothstep(1.0, 0.65, now.x) * smoothstep(1.2 * run_up + 0.2, 0.0, depth));
		shore = max(shore, 0.36 * smoothstep(1.2 + significant, 0.0, depth));
	}
	float flow = current_at(rest.y, depth) * (1.0 - smoothstep(0.02, 0.2, floes));
	if (abs(flow) > 0.1 && away < 900.0) {
		float lines = smoothstep(0.56, 0.74, drift_lines(rest, flow)) * exp(-away / 260.0);
		break_line = max(break_line, 0.72 * lines * smoothstep(0.0, 1.2, abs(flow)));
	}
	float foam = smoothstep(0.72, 0.92, lace + max(break_line, shore) * 0.45) * smoothstep(0.0, 0.35, break_line + shore);
	foam = clamp(foam + smoothstep(0.05, 0.0, behind) * 0.3, 0.0, 1.0);
	foam *= exp(-away / 2500.0);
	if (floes > 0.0) {
		// Crumbs of ice and slush between the floes, which are not drawn from afar.
		float crumbs = smoothstep(0.60, 0.70, lace + 0.13 * min(floes, 1.0)) * smoothstep(0.02, 0.3, floes);
		float slush = 0.10 * smoothstep(0.3, 0.8, floes);
		foam = max(foam, mix(max(0.8 * crumbs, slush), min(1.25 * floes, 1.0), smoothstep(5000.0, 6000.0, away)));
	}

	float f = 0.02 + 0.98 * pow(1.0 - clamp(dot(view, below ? -n : n), 0.0, 1.0), 5.0);
	vec3 through = (bottom * passed + body * (1.0 - passed)) * (1.0 - f);
	if (below) {
		vec3 crossed = exp(-absorbed * away * 0.3);
		// Outside a cone of 49 degrees about the vertical, the surface mirrors the water below.
		float bent_sine = 1.33 * sqrt(max(1.0 - pow(dot(view, n), 2.0), 0.0));
		crossed *= 1.0 - 0.97 * smoothstep(0.9, 1.04, bent_sine);
		through = bottom * crossed + scattered * day * 6.0 * (1.0 - crossed);
		SPECULAR = 0.0;
	}
	ALBEDO = mix(vec3(0.82, 0.86, 0.88), vec3(0.50, 0.55, 0.60), clamp(2.0 * floes, 0.0, 1.0)) * foam;
	EMISSION = through * (1.0 - foam);
	ROUGHNESS = mix(ROUGHNESS, 0.9, foam);
	// The first centimeters of water fade in, so that no hard line cuts the sand.
	ALPHA = clamp(behind * 9.0 + foam, 0.0, 1.0);
}

void light() {
	float through = LIGHT_IS_DIRECTIONAL ? cloud_light(world) : 1.0;
	vec3 lit = ATTENUATION * LIGHT_COLOR / PI * through;
	float nl = clamp(dot(NORMAL, LIGHT), 0.0, 1.0);
	DIFFUSE_LIGHT += lit * nl;
	vec3 h = normalize(LIGHT + VIEW);
	float nh = clamp(dot(NORMAL, h), 0.0, 1.0), nv = max(dot(NORMAL, VIEW), 0.02);
	float a = max(ROUGHNESS * ROUGHNESS, 0.003);
	float a2 = a * a;
	float d = nh * nh * (a2 - 1.0) + 1.0;
	float ggx = a2 / (PI * d * d);
	float g = 0.5 / mix(2.0 * nl * nv, nl + nv, a);
	float fresnel = 0.02 + 0.98 * pow(1.0 - clamp(dot(h, VIEW), 0.0, 1.0), 5.0);
	SPECULAR_LIGHT += min(ggx * g * fresnel * nl, 60.0) * LIGHT_COLOR * ATTENUATION * through;
}
