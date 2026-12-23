extends "res://tests/test_case.gd"
## Every seat and bed of the furniture catalog: the back rest or head end is behind (+z), the
## seat points are over the piece at the height of a cushion, and each piece has its picture.

const DIR := "res://assets/models/innen/%s/%s.glb"
## Heights a cushion or mattress may have (m); bunk beds and bar stools are higher.
const LOW := 0.2
const HIGH := 0.85
const HIGH_BUNK := 1.7
const USES := {"sitzen": SeatPoint.SEAT, "schlafen": SeatPoint.BED}
## Seats without a back, the same from all sides.
const ROUND: PackedStringArray = ["hocker", "kapsel", "pod", "hochbett"]


func test_backs_are_behind_and_points_on_the_cushion() -> void:
	var checked := 0
	var uses := HomeRules.usage_table()
	for m: Dictionary in HomeRules.catalog()["moebel"]:
		var use := str(uses.get(str(m["id"]), ""))
		if not USES.has(use):
			continue
		checked += 1
		var teil := str(m["id"])
		var node := (load(DIR % [m["ordner"], teil]) as PackedScene).instantiate() as Node3D
		if not _any(teil, ROUND):
			var back := _top_z(node)
			assert_true(back > 0.02, "%s: back at z %.2f" % [teil, back])
		if str(m["ordner"]) == "wohnungsmoebel":
			_points(node, m, str(USES[use]))
		node.free()
	assert_true(checked >= 45, "seats and beds: %d" % checked)


func test_every_piece_has_model_and_picture() -> void:
	for m: Dictionary in HomeRules.catalog()["moebel"]:
		var teil := str(m["id"])
		assert_true(ResourceLoader.exists(DIR % [m["ordner"], teil]), "model of %s" % teil)
		assert_true(ResourceLoader.exists(HomeEditorItems.THUMB_DIR % teil), "picture of %s" % teil)


func _points(node: Node3D, m: Dictionary, art: String) -> void:
	var teil := str(m["id"])
	var points := SeatPoint._places(node, "%s_%s" % [teil, art])
	if points.is_empty() and art == SeatPoint.BED:
		points = SeatPoint._places(node, "%s_%s" % [teil, SeatPoint.SEAT])
	assert_false(points.is_empty(), "%s has no point to sit or lie" % teil)
	for p: Node3D in points:
		var at := SeatPoint._local(p, node)
		var inside := absf(at.x) < float(m["breite"]) * 0.5 and absf(at.z) < float(m["tiefe"]) * 0.5
		assert_true(inside, "%s: point %s beside the piece" % [teil, at])
		var top := HIGH_BUNK if teil.contains("hochbett") else HIGH
		assert_true(at.y > LOW and at.y < top, "%s: point at height %.2f" % [teil, at.y])


## Mean z of the highest fifth of the model.
static func _top_z(node: Node3D) -> float:
	var all := PackedVector3Array()
	var lo := INF
	var hi := -INF
	for n: Node in node.find_children("*", "MeshInstance3D", true, false):
		if n.name.ends_with("_fern"):
			continue
		var xf := SeatPoint._frame(n as Node3D, node)
		for v: Vector3 in (n as MeshInstance3D).mesh.get_faces():
			var at := xf * v
			all.append(at)
			lo = minf(lo, at.y)
			hi = maxf(hi, at.y)
	var sum := 0.0
	var count := 0
	for v: Vector3 in all:
		if v.y > lerpf(lo, hi, 0.8):
			sum += v.z
			count += 1
	return sum / maxf(count, 1.0)


static func _any(teil: String, parts: PackedStringArray) -> bool:
	for p: String in parts:
		if teil.contains(p):
			return true
	return false
