## The fish of the streams and of the sea: where each lives, and its shape and colours.
##
## Ranges are read from the usual field guides and set by hand, not fitted.
##
## `warmth` is the range of mean temperature, in °C; `depth` that of the water, in meters, for the
## sea; `width` the narrowest stream. `size` is the length in meters, `tall` its height over it,
## `school` how many swim together. Colours: back, side, belly; `mark` is 0 for none, 1 spots,
## 2 bars, 3 a stripe along the side, 4 scales with bright edges, in the colour `ink`.
class_name Fish

const ALL := {
	"trout": {water = "stream", warmth = [2.0, 17.0], width = 0.0, often = 1.0, size = 0.36, tall = 0.23, school = 1,
		back = Color(0.27, 0.22, 0.10), side = Color(0.60, 0.46, 0.20), belly = Color(0.85, 0.78, 0.55), mark = 1, ink = Color(0.30, 0.07, 0.04)},
	"char": {water = "stream", warmth = [-12.0, 6.0], width = 0.0, often = 1.0, size = 0.42, tall = 0.22, school = 2,
		back = Color(0.13, 0.20, 0.20), side = Color(0.36, 0.38, 0.33), belly = Color(0.85, 0.30, 0.10), mark = 1, ink = Color(0.90, 0.72, 0.60)},
	"grayling": {water = "stream", warmth = [1.0, 13.0], width = 2.4, often = 0.6, size = 0.38, tall = 0.24, school = 3,
		back = Color(0.22, 0.25, 0.27), side = Color(0.55, 0.57, 0.56), belly = Color(0.85, 0.85, 0.80), mark = 4, ink = Color(0.30, 0.25, 0.36), sail = 1.9},
	"salmon": {water = "stream", warmth = [2.0, 15.0], width = 3.2, often = 0.35, size = 0.78, tall = 0.22, school = 2,
		back = Color(0.12, 0.19, 0.24), side = Color(0.62, 0.66, 0.68), belly = Color(0.92, 0.92, 0.90), mark = 1, ink = Color(0.05, 0.05, 0.06)},
	"barbel": {water = "stream", warmth = [12.0, 24.0], width = 2.0, often = 1.0, size = 0.52, tall = 0.18, school = 3,
		back = Color(0.24, 0.21, 0.10), side = Color(0.55, 0.45, 0.22), belly = Color(0.88, 0.82, 0.65), mark = 4, ink = Color(0.32, 0.25, 0.12)},
	"mountain_mullet": {water = "stream", warmth = [18.0, 34.0], width = 0.0, often = 1.0, size = 0.28, tall = 0.24, school = 4,
		back = Color(0.25, 0.27, 0.16), side = Color(0.62, 0.60, 0.42), belly = Color(0.92, 0.90, 0.80), mark = 3, ink = Color(0.20, 0.17, 0.10)},
	"cod": {water = "sea", warmth = [-14.0, 11.0], depth = [3.0, 60.0], often = 0.9, size = 0.72, tall = 0.24, school = 2,
		back = Color(0.32, 0.29, 0.17), side = Color(0.50, 0.46, 0.30), belly = Color(0.88, 0.86, 0.78), mark = 1, ink = Color(0.25, 0.18, 0.08)},
	"herring": {water = "sea", warmth = [-8.0, 13.0], depth = [1.6, 40.0], often = 1.0, size = 0.27, tall = 0.21, school = 9,
		back = Color(0.08, 0.20, 0.27), side = Color(0.72, 0.76, 0.78), belly = Color(0.94, 0.95, 0.95), mark = 0, ink = Color.BLACK},
	"mackerel": {water = "sea", warmth = [6.0, 19.0], depth = [2.0, 60.0], often = 1.0, size = 0.36, tall = 0.18, school = 7,
		back = Color(0.06, 0.30, 0.30), side = Color(0.66, 0.74, 0.74), belly = Color(0.95, 0.95, 0.93), mark = 2, ink = Color(0.02, 0.06, 0.09)},
	"sea_bass": {water = "sea", warmth = [9.0, 21.0], depth = [0.7, 12.0], often = 0.9, size = 0.55, tall = 0.24, school = 2,
		back = Color(0.20, 0.24, 0.26), side = Color(0.66, 0.69, 0.68), belly = Color(0.93, 0.93, 0.90), mark = 4, ink = Color(0.42, 0.45, 0.46)},
	"sea_bream": {water = "sea", warmth = [14.0, 24.0], depth = [1.0, 25.0], often = 1.0, size = 0.38, tall = 0.38, school = 4,
		back = Color(0.30, 0.34, 0.36), side = Color(0.70, 0.72, 0.70), belly = Color(0.93, 0.92, 0.88), mark = 4, ink = Color(0.55, 0.53, 0.40)},
	"sardine": {water = "sea", warmth = [12.0, 24.0], depth = [2.0, 50.0], often = 0.8, size = 0.18, tall = 0.20, school = 11,
		back = Color(0.08, 0.22, 0.24), side = Color(0.74, 0.76, 0.74), belly = Color(0.95, 0.95, 0.94), mark = 1, ink = Color(0.05, 0.08, 0.12)},
	"bonito": {water = "sea", warmth = [14.0, 27.0], depth = [9.0, 150.0], often = 0.5, size = 0.60, tall = 0.24, school = 4,
		back = Color(0.05, 0.12, 0.26), side = Color(0.66, 0.70, 0.74), belly = Color(0.93, 0.94, 0.95), mark = 2, ink = Color(0.03, 0.06, 0.14)},
	"snapper": {water = "sea", warmth = [20.0, 34.0], depth = [1.2, 40.0], often = 1.0, size = 0.42, tall = 0.29, school = 5,
		back = Color(0.38, 0.42, 0.55), side = Color(0.78, 0.68, 0.70), belly = Color(0.95, 0.90, 0.88), mark = 3, ink = Color(0.95, 0.74, 0.08)},
	"parrotfish": {water = "sea", warmth = [21.0, 34.0], depth = [0.9, 20.0], often = 0.9, size = 0.44, tall = 0.34, school = 2,
		back = Color(0.05, 0.36, 0.33), side = Color(0.10, 0.52, 0.46), belly = Color(0.30, 0.66, 0.62), mark = 4, ink = Color(0.80, 0.35, 0.40)},
	"mahi_mahi": {water = "sea", warmth = [20.0, 34.0], depth = [12.0, 200.0], often = 0.5, size = 1.0, tall = 0.24, school = 2,
		back = Color(0.03, 0.30, 0.42), side = Color(0.42, 0.62, 0.20), belly = Color(0.92, 0.80, 0.22), mark = 1, ink = Color(0.05, 0.22, 0.45), sail = 1.5},
}


## The kinds that live in some water, with their weights. `size` is the depth of the sea, or the
## width of a stream.
static func living(water: String, warmth: float, size: float) -> Dictionary:
	var out := {}
	for kind: String in ALL:
		var f: Dictionary = ALL[kind]
		if f.water != water:
			continue
		if water == "sea" and (size < f.depth[0] or size > f.depth[1]) or water == "stream" and size < f.width:
			continue
		var middle: float = (f.warmth[0] + f.warmth[1]) * 0.5
		var half: float = (f.warmth[1] - f.warmth[0]) * 0.5
		var fit: float = 1.0 - pow((warmth - middle) / half, 2.0)
		if fit > 0.0:
			out[kind] = fit * f.often
	return out


## One of them by its weight; empty when nothing lives there. `luck` is in [0, 1).
static func pick(kinds: Dictionary, luck: float) -> String:
	var sum := 0.0
	for kind: String in kinds:
		sum += kinds[kind]
	for kind: String in kinds:
		luck -= kinds[kind] / sum
		if luck < 0.0:
			return kind
	return ""


static func material(kind: String) -> ShaderMaterial:
	var f: Dictionary = ALL[kind]
	var out := ShaderMaterial.new()
	out.shader = load("res://shaders/fish.gdshader")
	for part: String in ["back", "side", "belly", "ink"]:
		out.set_shader_parameter(part, f[part])
	out.set_shader_parameter("mark", f.mark)
	out.set_shader_parameter("size", f.size)
	return out


## A fish of its real size along Z, its head at -Z. UV is the way from nose to tail and the
## height over the middle, -1 at the belly and 1 at the back; UV2.x is 1 on the fins.
static func mesh(kind: String) -> ArrayMesh:
	var f: Dictionary = ALL[kind]
	var long: float = f.size
	var tall: float = f.size * f.tall * 0.5
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	const RINGS := 26
	const SIDES := 14
	var body := func(i: int, k: int) -> Vector3:
		var t := float(i) / RINGS
		# Full behind the head, thin at the root of the tail.
		var h := tall * (pow(sin(PI * pow(t * 0.93 + 0.004, 0.70)), 0.92) + 0.16 * smoothstep(0.6, 1.0, t))
		var a := TAU * k / SIDES
		return Vector3(cos(a) * h * 0.52 * (1.0 - 0.55 * smoothstep(0.55, 1.0, t)), sin(a) * h, (t * 0.84 - 0.5) * long)
	for i in RINGS:
		for k in SIDES:
			for c: Array in [[0, 0], [1, 1], [0, 1], [0, 0], [1, 0], [1, 1]]:
				tool.set_uv(Vector2(float(i + c[0]) / RINGS * 0.84, sin(TAU * (k + c[1]) / SIDES)))
				tool.set_uv2(Vector2.ZERO)
				tool.set_smooth_group(0)
				tool.add_vertex(body.call(i + c[0], k + c[1]))
	var fin := func(points: Array) -> void:
		for k in range(1, points.size() - 1):
			for p: Vector3 in [points[0], points[k], points[k + 1]]:
				tool.set_uv(Vector2(p.z / long + 0.5, clampf(p.y / tall, -1.0, 1.0)))
				tool.set_uv2(Vector2(1, 0))
				tool.set_smooth_group(-1)
				tool.add_vertex(p)
	var end := 0.33 * long
	var spread := tall * 1.25
	# The tail is a fork of two blades.
	fin.call([Vector3(0, 0, end), Vector3(0, spread, 0.5 * long), Vector3(0, spread * 0.25, 0.43 * long), Vector3(0, 0, 0.415 * long)])
	fin.call([Vector3(0, 0, end), Vector3(0, 0, 0.415 * long), Vector3(0, -spread * 0.25, 0.43 * long), Vector3(0, -spread, 0.5 * long)])
	var sail: float = f.get("sail", 1.0) * tall
	fin.call([Vector3(0, tall * 0.85, -0.14 * long), Vector3(0, tall * 0.9 + sail * 0.62, -0.06 * long), Vector3(0, tall * 0.8 + sail * 0.35, 0.10 * long), Vector3(0, tall * 0.62, 0.13 * long)])
	fin.call([Vector3(0, -tall * 0.62, 0.10 * long), Vector3(0, -tall * 1.05, 0.17 * long), Vector3(0, -tall * 0.35, 0.21 * long)])
	for side: float in [-1.0, 1.0]:
		fin.call([Vector3(side * tall * 0.42, -tall * 0.25, -0.22 * long), Vector3(side * tall * 1.0, -tall * 0.75, -0.10 * long), Vector3(side * tall * 0.45, -tall * 0.55, -0.13 * long)])
		fin.call([Vector3(side * tall * 0.18, -tall * 0.85, 0.0), Vector3(side * tall * 0.5, -tall * 1.25, 0.07 * long), Vector3(side * tall * 0.15, -tall * 0.85, 0.05 * long)])
	tool.generate_normals()
	var out := tool.commit()
	out.surface_set_material(0, material(kind))
	return out
