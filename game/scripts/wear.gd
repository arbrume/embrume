## What a storm does to what was built, as rules alone: how firmly a piece holds, the load of the
## wind on it, and how fast it gives way. The numbers are chosen by judgement, so that a house whose
## pieces all hold each other stands every storm.
class_name Wear

## Wind that loads a piece with 1, in meters per second. No more counts: gusts beyond it are rare.
const FULL := 30.0
## Below this wind nothing is harmed.
const LEAST := 13.0
## Wear per hour of the game for a load twice what a piece holds.
const PACE := 0.35
## Firmness of each piece when others hold it on all sides.
const FIRM := {"floor": 1.4, "wall": 1.6, "wattle": 0.98, "doorway": 1.5, "window": 1.5, "rail": 1.8, "frame": 1.2, "roof": 1.45, "gable": 1.9, "stairs": 1.6}
const LEAN_TO := 0.42


## The load a piece stands. `strength` is its support from the ground up (`Building`), `others` the
## number of pieces that touch it: one alone at its edge gives way far sooner.
static func hold(kind: String, strength: float, others: int) -> float:
	var brace := lerpf(0.30, 1.10, clampf((others - 1) / 3.0, 0.0, 1.0))
	if kind == "floor" and strength >= 1.0:
		brace = 1.0
	return FIRM[kind] * pow(maxf(strength, 0.0), 1.5) * brace


## The load of a wind. A floor near the ground gives it little to push, a roof on open frames is
## lifted from below too.
static func load_of(wind: float, kind: String, low: bool, open: bool) -> float:
	if wind < LEAST:
		return 0.0
	var share := pow(minf(wind / FULL, 1.0), 2.0)
	if kind == "floor" and low:
		share *= 0.5
	return share * (2.2 if open else 1.0)


## Wear in some hours, 1 being the end of it. What is worn holds less, but nothing goes at once: it
## takes hours, in which one sees it and can mend it.
static func gain(load_now: float, held: float, worn: float, hours: float) -> float:
	return clampf(load_now / maxf(held * (1.0 - 0.3 * worn), 0.02) - 1.0, 0.0, 1.2) * PACE * hours


## Share of the wind that a rise of the ground upwind keeps off, by its slope as seen from the place,
## and that trees keep off, by how closed their crowns are.
static func lee(slope: float, crowns: float) -> float:
	return 1.0 - (1.0 - 0.65 * smoothstep(0.04, 0.35, slope)) * (1.0 - 0.60 * smoothstep(0.15, 0.7, crowns))


## What a mended piece takes for each stroke, and the wear that a stroke undoes.
const STROKE := 0.35


static func costs(kind: String) -> Dictionary:
	match kind:
		"roof", "shelter":
			return {"fibre": 2}
		"wattle":
			return {"stick": 1, "fibre": 1}
	return {"stick": 1}
