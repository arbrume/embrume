// The curve of the world. Only the drawing bends: what is told of a place stays flat.
#ifndef HORIZON
#define HORIZON

// The eye of the player, in every pass, then one over twice the radius (`Horizon`).
global uniform vec4 horizon;

// How much lower than on a flat world a place is drawn, in meters.
float sinking(vec2 xz) {
	vec2 way = xz - horizon.xz;
	return dot(way, way) * horizon.w;
}

vec3 sunk(vec3 at) {
	return vec3(at.x, at.y - sinking(at.xz), at.z);
}

#endif
