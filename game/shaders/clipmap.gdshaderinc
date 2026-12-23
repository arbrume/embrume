// Nested square grids about the camera. The vertices of a grid are whole numbers; near its
// edge the odd ones slide onto the even ones, which are those of the next coarser grid.
instance uniform float cell = 1.0;
// Center of the finer grid inside this one, and half its side; none for a negative side.
instance uniform vec3 inner = vec3(0.0, 0.0, -1.0);
uniform float half_cells = 96.0;

vec2 clipmap(vec3 vertex, vec3 origin) {
	float edge = max(abs(vertex.x), abs(vertex.z)) / half_cells;
	float slide = smoothstep(0.78, 0.96, edge);
	vec2 odd = mod(vertex.xz, 2.0);
	return origin.xz + (vertex.xz - odd * slide) * cell;
}

bool covered_by_finer(vec2 xz) {
	vec2 d = abs(xz - inner.xy);
	return max(d.x, d.y) < inner.z;
}
