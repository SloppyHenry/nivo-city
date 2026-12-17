class_name TerrainRay
extends RefCounted
## Ray against the terrain: marches with growing steps, then bisects the crossing.

## First step and step growth per sample along the ray in m.
const FIRST_STEP := 2.0
const GROWTH := 1.03
const MAX_STEPS := 400
const REFINE := 10


## First point (xz) where the ray [param from] + t · [param dir] dips below the terrain,
## up to [param max_dist] m; null if there is none.
static func hit(ground: GroundHeight, from: Vector3, dir: Vector3, max_dist: float) -> Variant:
	var t := 0.0
	var step := FIRST_STEP
	var prev := 0.0
	for i: int in MAX_STEPS:
		var q := from + dir * t
		if q.y <= ground.height_at(q.x, q.z):
			return _refine(ground, from, dir, prev, t) if i > 0 else null
		prev = t
		t += step
		step *= GROWTH
		if t > max_dist:
			return null
	return null


static func _refine(
	ground: GroundHeight, from: Vector3, dir: Vector3, a: float, b: float
) -> Vector2:
	for i: int in REFINE:
		var m := (a + b) * 0.5
		var q := from + dir * m
		if q.y <= ground.height_at(q.x, q.z):
			b = m
		else:
			a = m
	var p := from + dir * b
	return Vector2(p.x, p.z)
