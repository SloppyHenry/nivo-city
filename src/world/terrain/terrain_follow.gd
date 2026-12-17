class_name TerrainFollow
extends RefCounted
## Streets and houses follow the terrain. Streets and tracks get a longitudinal profile
## (Rust, [code]StreetProfileNative[/code]): terrain sampled every 4 m, grade limited to the
## class limit, crests and sags rounded, one flat height per junction. Where the limit
## can't follow the hillside the street runs on an embankment or in a cut, which the
## terrain shows via [ConformedHeight]. Only the points needed for the shape are kept,
## so the street graph doesn't slow down. Lines with a stored profile
## ([SegmentProfile]) stay as they are and fix their nodes. Houses sit on the lowest
## point of their footprint. A flat grid without stored profiles changes nothing.
## Without the library: the old way (terrain every 60 m, smoothed, no limit).

## Fallback: largest point spacing in m. More points make the street graph slow
## (16 m: 27 s instead of 4 s), which is why the Rust profile thins its points.
const STEP := 60.0
const SMOOTH_PASSES := 3
const NATIVE := &"StreetProfileNative"
## Grade limit of rails.
const TRACK_GRADE := 0.035
## Rounding half window (crest/sag) in m: wide streets, other streets, rails.
const ROUND_WIDE := 24.0
const ROUND := 14.0
const ROUND_TRACK := 40.0

## Switches the Rust profile off (comparisons in tests and benchmarks). Default false on
## purpose: a static initializer may not run when a script is compiled before the autoloads.
static var native_off := false

var field: HeightField
## Don't touch anything for flat terrain (Neontal stays bit-identical).
var active := false


func set_field(f: HeightField) -> void:
	field = f
	active = f != null and not f.is_flat()


## Sets the heights of all streets and tracks of [plan] onto the terrain.
func apply(plan: StreetPlanData) -> void:
	if not active and not has_fixed(plan):
		return
	if native():
		TerrainFollowNative.apply(plan, field if active else null)
		return
	if not active:
		return
	for r: StreetPlanData.Poly in plan.roads + plan.tracks:
		if not r.fixed:
			r.points = profile(r.points, field)


static func native() -> bool:
	return not native_off and ClassDB.class_exists(NATIVE)


static func has_fixed(plan: StreetPlanData) -> bool:
	for r: StreetPlanData.Poly in plan.roads + plan.tracks:
		if r.fixed:
			return true
	return false


## Grade limit of class [param cls] (-1 = rails) in [param plan].
static func limit_of(plan: StreetPlanData, cls: int) -> float:
	if cls < 0:
		return TRACK_GRADE
	var limits: Array[float] = (
		plan.max_grade if not plan.max_grade.is_empty() else StreetGrades.MAX_GRADE
	)
	return limits[clampi(cls, 0, limits.size() - 1)]


## Rounding half window for class [param cls] (-1 = rails).
static func round_of(cls: int) -> float:
	if cls < 0:
		return ROUND_TRACK
	if cls == StreetGraph.Class.STAIRS:
		return 0.0
	var wide := [StreetGraph.Class.MAIN, StreetGraph.Class.BOULEVARD, StreetGraph.Class.HIGHWAY]
	return ROUND_WIDE if wide.has(cls) else ROUND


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
