class_name TerrainFollow
extends RefCounted
## Streets and houses follow the terrain. Streets and tracks get their height from the
## grid, smoothed along the line (nodes stay unchanged, so junctions fit);
## the terrain itself cuts in slopes via [ConformedHeight]. Houses sit on the
## lowest point of their footprint. A flat grid changes nothing.

## Largest point spacing of the street lines in m (longer segments are subdivided). More
## points quickly make the street graph very slow (16 m: 27 s instead of 4 s).
const STEP := 60.0
const SMOOTH_PASSES := 3

var field: HeightField
## Don't touch anything for flat terrain (Neontal stays bit-identical).
var active := false


func set_field(f: HeightField) -> void:
	field = f
	active = f != null and not f.is_flat()


## Sets the heights of all streets and tracks of [plan] onto the terrain.
func apply(plan: StreetPlanData) -> void:
	if not active:
		return
	for r: StreetPlanData.Poly in plan.roads:
		r.points = profile(r.points, field)
	for r: StreetPlanData.Poly in plan.tracks:
		r.points = profile(r.points, field)


## Line [pts] subdivided, with terrain height (never under water) and smoothed; ends fixed.
static func profile(pts: Array[Vector3], f: HeightField) -> Array[Vector3]:
	var out: Array[Vector3] = []
	for j: int in pts.size():
		out.append(pts[j])
		if j + 1 < pts.size():
			var a := Vector2(pts[j].x, pts[j].z)
			var b := Vector2(pts[j + 1].x, pts[j + 1].z)
			for k: int in range(1, ceili(a.distance_to(b) / STEP)):
				var p := a.lerp(b, float(k) / ceili(a.distance_to(b) / STEP))
				out.append(Vector3(p.x, 0.0, p.y))
	var ys := PackedFloat32Array()
	for p: Vector3 in out:
		ys.append(maxf(f.height_at(p.x, p.z), 0.0))
	for pass_i: int in SMOOTH_PASSES:
		var src := ys.duplicate()
		for i: int in range(1, ys.size() - 1):
			ys[i] = src[i - 1] * 0.25 + src[i] * 0.5 + src[i + 1] * 0.25
	for i: int in out.size():
		out[i].y = ys[i]
	return out


## Height at which a house with footprint [foot] around [origin] stands.
static func house_height(ground: GroundHeight, origin: Vector2, foot: PackedVector2Array) -> float:
	var low := ground.height_at(origin.x, origin.y)
	for q: Vector2 in foot:
		low = minf(low, ground.height_at(q.x, q.y))
	return maxf(low, 0.0)


## Messages about streets above the grade limit of their class.
static func warnings(plan: StreetPlanData) -> Array[String]:
	var limits: Array[float] = (
		plan.max_grade if not plan.max_grade.is_empty() else StreetGrades.MAX_GRADE
	)
	return StreetGrades.plan_violations(plan, limits)
