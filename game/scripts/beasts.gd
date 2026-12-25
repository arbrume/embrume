## The furry beasts besides the bears, for `Bear`, which draws them all: looks, ways of moving, actions.
class_name Beasts

## As `Bear.ALL`; `tall` is the height at the shoulder of the model, `hair` its longest hair in meters.
const ALL := {
	"wolf": {name = "Grey wolf", latin = "Canis lupus", size = 0.80, tall = 0.80, mass = 42.0, meat = 4, hides = 1, hair = 0.034, chest = 0.66, girth = 0.27,
		coat = Color(0.33, 0.31, 0.285), tips = Color(0.50, 0.47, 0.43), muzzle = Color(0.70, 0.67, 0.61), legs = Color(0.52, 0.47, 0.40), grey = 0.7},
	"sabre_cat": {name = "Sabre-toothed cat", latin = "Smilodon", size = 1.05, tall = 1.0, mass = 220.0, meat = 24, hides = 2, hair = 0.013, chest = 0.76, girth = 0.32,
		coat = Color(0.56, 0.40, 0.235), tips = Color(0.68, 0.51, 0.32), muzzle = Color(0.86, 0.80, 0.69), legs = Color(0.58, 0.43, 0.27), spots = 0.55},
	"mammoth": {name = "Woolly mammoth", latin = "Mammuthus primigenius", size = 3.0, tall = 1.0, mass = 5000.0, meat = 120, hides = 8, hair = 0.052, chest = 0.66, slow = 1.5,
		coat = Color(0.190, 0.140, 0.108), tips = Color(0.325, 0.240, 0.178), muzzle = Color(0.27, 0.215, 0.180), legs = Color(0.145, 0.108, 0.086)},
}
## Gaits by eye, within what is known of dogs and cats: a walk, a trot, and a gallop that bends the back.
const BUILDS := {
	"wolf": {
		gaits = [
			{name = "walk", upto = 1.5, beats = [0.0, 0.22, 0.5, 0.72], time = [1.10, -0.26], ground = [0.68, -0.06],
				lift = 0.07, crouch = 0.022, bob = 0.008, sway = 0.012, heel = 0.7, bob_at = 0.30, narrow = 0.4},
			{name = "trot", upto = 4.2, beats = [0.0, 0.5, 0.5, 0.0], time = [0.66, -0.045], ground = [0.48, -0.030],
				lift = 0.10, crouch = 0.035, bob = 0.016, sway = 0.004, heel = 0.9, bob_at = 0.21, narrow = 0.6},
			{name = "gallop", upto = 99.0, beats = [0.0, 0.55, 0.10, 0.65], time = [0.48, -0.008], ground = [0.34, -0.011],
				lift = 0.15, crouch = 0.060, bob = 0.050, rock = 0.11, flex = 0.48, heel = 1.0, narrow = 0.5},
		],
		toe_hind = Vector3(0, -0.053, -0.055), toe_fore = Vector3(0, -0.053, -0.050),
		sweep = 0.92, lead_hind = 0.42, lead_fore = 0.48, fold_hind = 0.6, spring_hind = 2.0, fold_fore = -1.2, stoop = 0.10, lie = 0.42, girth = 0.14, nod = 1.2, tail = 1.1,
		neck = {rest = [-0.30, -0.16, 0.16], alert = [0.42, 0.18, -0.24], run = [-0.10, -0.06, 0.12]},
		crop = 0.24, face = -0.60, mouth = Vector3(0, -0.04, -0.21), bite = 0.05,
	},
	"sabre_cat": {
		gaits = [
			{name = "walk", upto = 1.7, beats = [0.0, 0.21, 0.5, 0.71], time = [1.35, -0.28], ground = [0.71, -0.06],
				lift = 0.08, crouch = 0.030, bob = 0.010, sway = 0.020, heel = 0.75, bob_at = 0.30, narrow = 0.4},
			{name = "trot", upto = 4.0, beats = [0.0, 0.5, 0.5, 0.0], time = [0.78, -0.050], ground = [0.50, -0.028],
				lift = 0.11, crouch = 0.045, bob = 0.018, sway = 0.008, heel = 0.9, bob_at = 0.21, narrow = 0.5},
			{name = "gallop", upto = 99.0, beats = [0.0, 0.52, 0.12, 0.64], time = [0.54, -0.009], ground = [0.35, -0.011],
				lift = 0.18, crouch = 0.075, bob = 0.060, rock = 0.13, flex = 0.52, heel = 1.0, narrow = 0.4},
		],
		toe_hind = Vector3(0, -0.064, -0.080), toe_fore = Vector3(0, -0.066, -0.080),
		sweep = 0.90, lead_hind = 0.42, lead_fore = 0.48, fold_hind = 0.6, spring_hind = 1.8, fold_fore = -1.1, stoop = 0.12, lie = 0.42, girth = 0.20, nod = 0.9, tail = 0.7,
		neck = {rest = [-0.38, -0.14, 0.22], alert = [0.30, 0.10, -0.20], run = [-0.10, -0.04, 0.10]},
		crop = 0.24, face = -0.55, mouth = Vector3(0, -0.06, -0.24), bite = 0.03,
	},
	# As elephants do, it only walks, faster and faster.
	"mammoth": {
		gaits = [
			{name = "walk", upto = 1.5, beats = [0.0, 0.22, 0.5, 0.72], time = [1.35, -0.30], ground = [0.70, -0.08],
				lift = 0.055, crouch = 0.034, bob = 0.008, sway = 0.020, heel = 0.4, bob_at = 0.30, narrow = 0.25},
			{name = "amble", upto = 99.0, beats = [0.0, 0.20, 0.5, 0.70], time = [1.02, -0.09], ground = [0.62, -0.055],
				lift = 0.075, crouch = 0.028, bob = 0.012, sway = 0.016, heel = 0.5, bob_at = 0.22, narrow = 0.3},
		],
		toe_hind = Vector3(0, -0.100, -0.045), toe_fore = Vector3(0, -0.105, -0.050),
		sweep = 0.62, lead_hind = 0.45, lead_fore = 0.50, fold_hind = 0.0, spring_hind = 0.0, fold_fore = 0.0, stoop = 0.05, lie = 0.30, girth = 0.24, nod = 0.5, tail = 0.5,
		neck = {rest = [-0.06, -0.03, 0.04], alert = [0.16, 0.06, 0.02], run = [0.04, 0.02, 0.0]},
		crop = 0.10, face = -0.30, mouth = Vector3(0, -0.16, -0.15), bite = 0.0,
	},
}
## As `Bear.ACTS`, which they know too.
const ACTS := {
	"feed": {time = 6.0, loop = [0.5, 5.4], keys = {trunk = [[0, 0], [0.8, 0.25], [1.6, 0.15], [2.2, 0.55], [3.2, 0.85], [4.4, 0.80], [5.4, 0.1], [6.0, 0]],
		roll_up = [[0, 0], [0.8, 0.12], [1.6, -0.35], [2.2, -0.6], [3.2, -1.15], [4.4, -1.10], [5.4, 0.05], [6.0, 0]], jaw = [[0, 0], [2.8, 0], [3.3, 0.35], [3.8, 0.05], [4.2, 0.25], [4.6, 0.02], [5.0, 0.2], [5.4, 0], [6.0, 0]]}},
	"trumpet": {time = 2.2, keys = {trunk = [[0, 0], [0.5, 1.5], [1.6, 1.45], [2.2, 0]], roll_up = [[0, 0], [0.5, 0.35], [1.6, 0.30], [2.2, 0]], neck = [[0, 0], [0.5, 0.18], [1.6, 0.16], [2.2, 0]],
		jaw = [[0, 0], [0.5, 0.45], [1.5, 0.35], [2.2, 0]], height = [[0, 0], [0.5, 0.01], [2.2, 0]]}},
	"gore": {time = 1.3, hits = [0.42, 0.62], keys = {neck = [[0, 0], [0.36, -0.42], [0.60, 0.35], [1.3, 0]], trunk = [[0, 0], [0.3, 0.9], [0.9, 0.9], [1.3, 0]], roll_up = [[0, 0], [0.3, -0.7], [0.9, -0.7], [1.3, 0]],
		forward = [[0, 0], [0.36, -0.04], [0.58, 0.12], [1.3, 0]], pitch = [[0, 0], [0.36, -0.05], [0.6, 0.05], [1.3, 0]], head_roll = [[0, 0], [0.4, 0.15], [0.65, -0.2], [1.3, 0]]}},
	"bite": {time = 0.75, hits = [0.26, 0.40], keys = {forward = [[0, 0], [0.16, -0.08], [0.30, 0.22], [0.75, 0]], neck = [[0, 0], [0.16, 0.22], [0.30, -0.25], [0.75, 0]],
		jaw = [[0, 0], [0.18, 0.75], [0.30, 0.60], [0.38, 0.0], [0.75, 0]], pitch = [[0, 0], [0.16, 0.08], [0.32, -0.08], [0.75, 0]], head_roll = [[0, 0], [0.38, 0.25], [0.55, -0.25], [0.75, 0]]}},
	"snarl": {time = 1.3, keys = {neck = [[0, 0], [0.25, -0.32], [1.0, -0.30], [1.3, 0]], jaw = [[0, 0], [0.25, 0.22], [0.6, 0.30], [1.0, 0.18], [1.3, 0]], height = [[0, 0], [0.25, -0.05], [1.0, -0.05], [1.3, 0]]}},
	"howl": {time = 4.0, keys = {neck = [[0, 0], [0.7, 0.75], [3.3, 0.70], [4.0, 0]], muzzle = [[0, 0], [0.7, 0.55], [3.3, 0.50], [4.0, 0]], jaw = [[0, 0], [0.8, 0.28], [3.0, 0.24], [3.5, 0], [4.0, 0]]}},
	"crouch": {time = 0.95, keys = {height = [[0, 0], [0.35, -0.16], [0.80, -0.18], [0.95, -0.05]], pitch = [[0, 0], [0.4, -0.06], [0.95, 0.10]], neck = [[0, 0], [0.4, -0.18], [0.95, 0.1]],
		aside = [[0, 0], [0.45, 0], [0.53, 0.02], [0.61, -0.02], [0.69, 0.02], [0.77, -0.01], [0.95, 0]], jaw = [[0, 0], [0.7, 0], [0.95, 0.6]]}},
	"leap": {time = 0.85, hits = [0.14, 0.62], keys = {height = [[0, 0], [0.30, 0.34], [0.60, 0.05], [0.85, 0]], pitch = [[0, 0.10], [0.28, 0.22], [0.60, -0.12], [0.85, 0]],
		paw_l = [[0, Vector3(0.12, -0.35, -0.75)], [0.40, Vector3(0.15, -0.15, -0.95)], [0.62, Vector3(0.05, -0.75, -0.55)]], paw_r = [[0, Vector3(0.12, -0.35, -0.75)], [0.40, Vector3(0.15, -0.15, -0.95)], [0.62, Vector3(0.05, -0.75, -0.55)]],
		paw_lw = [[0, 0], [0.10, 1], [0.52, 1], [0.66, 0]], paw_rw = [[0, 0], [0.10, 1], [0.52, 1], [0.66, 0]], jaw = [[0, 0.6], [0.40, 1.15], [0.62, 0.3], [0.85, 0]], neck = [[0, 0], [0.30, 0.30], [0.55, -0.35], [0.85, 0]], wrist = [[0, -0.3]]}},
}
