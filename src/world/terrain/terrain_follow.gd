class_name TerrainFollow
extends RefCounted
## Straßen und Häuser folgen dem Gelände (B5). Straßen und Gleise bekommen ihre Höhe aus dem
## Gitter, geglättet entlang der Linie (Knoten bleiben unverändert, so passen Kreuzungen);
## das Gelände selbst schneidet über [ConformedHeight] Böschungen ein. Häuser sitzen auf dem
## tiefsten Punkt ihres Grundrisses. Ein flaches Gitter ändert nichts.

## Höchster Punktabstand der Straßenlinien in m (längere Segmente werden unterteilt). Mehr
## Punkte machen den Straßengraphen schnell sehr langsam (16 m: 27 s statt 4 s).
const STEP := 60.0
const SMOOTH_PASSES := 3

var field: HeightField
## Für flaches Gelände nichts anfassen (Neontal bleibt bitgleich).
var active := false


func set_field(f: HeightField) -> void:
	field = f
	active = f != null and not f.is_flat()


## Setzt die Höhen aller Straßen und Gleise von [plan] aufs Gelände.
func apply(plan: StreetPlanData) -> void:
	if not active:
		return
	for r: StreetPlanData.Poly in plan.roads:
		r.points = profile(r.points, field)
	for r: StreetPlanData.Poly in plan.tracks:
		r.points = profile(r.points, field)


## Linie [pts] unterteilt, mit Geländehöhe (nie unter Wasser) und geglättet; Enden fest.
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


## Höhe, auf der ein Haus mit dem Grundriss [foot] um [origin] steht.
static func house_height(ground: GroundHeight, origin: Vector2, foot: PackedVector2Array) -> float:
	var low := ground.height_at(origin.x, origin.y)
	for q: Vector2 in foot:
		low = minf(low, ground.height_at(q.x, q.y))
	return maxf(low, 0.0)


## Meldungen zu Straßen über der Steigungsgrenze ihrer Klasse.
static func warnings(plan: StreetPlanData) -> Array[String]:
	var limits: Array[float] = (
		plan.max_grade if not plan.max_grade.is_empty() else StreetGrades.MAX_GRADE
	)
	return StreetGrades.plan_violations(plan, limits)
