// The curve of the world. Only the drawing bends: what is told of a place stays flat.
#ifndef HORIZON
#define HORIZON

// x and z of the eye of the player, in every pass, and in w one over twice the radius (`Horizon`);
// y is 1 in the frame in which the eye passes the seam.
global uniform vec4 horizon;

// Way around the world, which repeats in x, and from north to south (`embrume_world::grid`).
const float WORLD_WIDTH = 32768.0;
const float WORLD_DEPTH = 16384.0;

// The place with x in the range of the world.
float wrap(float x) {
	return x - WORLD_WIDTH * floor(x / WORLD_WIDTH + 0.5);
}

// Shortest way from `a` to `b`, which may cross the seam.
vec2 gap(vec2 a, vec2 b) {
	return vec2(wrap(b.x - a.x), b.y - a.y);
}

// How much lower than on a flat world a place is drawn, in meters. With `gap`, ground that is drawn
// more than half the world away would rise again; only the places before a jump need it (motion).
float sinking(vec2 xz) {
	vec2 way = horizon.y > 0.5 ? gap(horizon.xz, xz) : xz - horizon.xz;
	return dot(way, way) * horizon.w;
}

vec3 sunk(vec3 at) {
	return vec3(at.x, at.y - sinking(at.xz), at.z);
}

#endif
