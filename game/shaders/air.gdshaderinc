// The air above the sea and what it takes from the light.
uniform float haze = 1.0;

const float GROUND = 6360000.0;
const float TOP = 6440000.0;
const vec3 RAYLEIGH = vec3(5.8e-6, 13.6e-6, 33.1e-6);
const vec3 OZONE = vec3(0.65e-6, 1.88e-6, 0.085e-6);
const float MIE = 5.0e-6;
const float SUN = 21.0;

float exit_distance(vec3 p, vec3 d, float radius) {
	float b = dot(p, d), c = dot(p, p) - radius * radius;
	float h = b * b - c;
	return h < 0.0 ? -1.0 : -b + sqrt(h);
}

bool hits_ground(vec3 p, vec3 d) {
	float b = dot(p, d);
	return b < 0.0 && b * b - dot(p, p) + GROUND * GROUND > 0.0;
}

vec3 density(float h) {
	return vec3(exp(-h / 8000.0), exp(-h / 1200.0) * haze, max(0.0, 1.0 - abs(h - 25000.0) / 15000.0));
}

vec3 extinction(vec3 depth) {
	return exp(-(RAYLEIGH * depth.x + vec3(MIE * 1.1) * depth.y + OZONE * depth.z));
}

vec3 depth_to_space(vec3 p, vec3 d) {
	float way = exit_distance(p, d, TOP), at = 0.0;
	vec3 sum = vec3(0.0);
	// Steps that grow with the distance, as the air thins.
	for (int i = 0; i < 6; i++) {
		float next = way * pow(float(i + 1) / 6.0, 2.0);
		sum += density(length(p + d * (at + next) * 0.5) - GROUND) * (next - at);
		at = next;
	}
	return sum;
}

vec3 sunlight(vec3 p, vec3 d) {
	return hits_ground(p, d) ? vec3(0.0) : extinction(depth_to_space(p, d));
}
