extends "res://tests/test_case.gd"
## Every seat and bed of the furniture catalog: the back rest or head end is behind (+z), the
## seat points are over the piece at the height of a cushion, and each piece has its picture.

const DIR := "res://assets/models/innen/%s/%s.glb"
## Heights a cushion or mattress may have (m); bunk beds and bar stools are higher.
const LOW := 0.2
const HIGH := 0.85
const HIGH_BUNK := 1.7
const USES := {"sitzen": SeatPoint.SEAT, "schlafen": SeatPoint.BED}
const BUNKS: PackedStringArray = ["hochbett", "etagenbett"]
## Hospital beds and stretchers, at the height of a nurse's hands.
const HIGH_CLINIC := 0.95
## Seats without a back, the same from all sides, or with a desk higher than their back.
const ROUND: PackedStringArray = [
	"hocker",
	"kapsel",
	"pod",
	"hochbett",
	"etagenbett",
	"hoersaalbank",
	"orgelbank",
	"sitznische",
	"biergarnitur",
	"betonbank",
]
## Models without a seat point; they take the height of their kind.
const NO_POINT: PackedStringArray = [
	"palettensofa", "palettensessel", "schuhhocker", "friseurstuhl"
]


func test_backs_are_behind_and_points_on_the_cushion() -> void:
	var checked := 0
	var uses := HomeRules.usage_table()
	for m: Dictionary in HomeRules.catalog()["moebel"]:
		var use := str(uses.get(str(m["id"]), ""))
		if not USES.has(use):
			continue
		checked += 1
		var teil := str(m["id"])
		var model := (load(DIR % [m["ordner"], teil]) as PackedScene).instantiate() as Node3D
		var node := HomePieceModel.centred(model, teil)
		if not _any(teil, ROUND):
			var turn := SeatPoint.turn(node, teil, str(USES[use]))
			var back := _top(node).dot(Vector3.BACK.rotated(Vector3.UP, turn))
			assert_true(back > 0.02, "%s: back at %.2f" % [teil, back])
		if str(m["ordner"]) != "moebel" and not teil in NO_POINT:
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
		if at.y < SeatPoint.LOW:
			at = SeatPoint._on_top(node, at)
		var inside := absf(at.x) < float(m["breite"]) * 0.5 and absf(at.z) < float(m["tiefe"]) * 0.5
		assert_true(inside, "%s: point %s beside the piece" % [teil, at])
		var top := HIGH_BUNK if _any(teil, BUNKS) else HIGH
		if teil.begins_with("med_"):
			top = HIGH_CLINIC
		assert_true(at.y > LOW and at.y < top, "%s: point at height %.2f" % [teil, at.y])


## Middle of the highest fifth of the model.
static func _top(node: Node3D) -> Vector3:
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
	var sum := Vector3.ZERO
	var count := 0
	for v: Vector3 in all:
		if v.y > lerpf(lo, hi, 0.8):
			sum += v
			count += 1
	return sum / maxf(count, 1.0)


static func _any(teil: String, parts: PackedStringArray) -> bool:
	for p: String in parts:
		if teil.contains(p):
			return true
	return false


func test_models_from_other_buildings_stand_on_their_spot() -> void:
	var checked := 0
	for m: Dictionary in HomeRules.catalog()["moebel"]:
		if not m.has("versatz") and str(m["ordner"]) in ["wohnungsmoebel", "moebel"]:
			continue
		checked += 1
		var teil := str(m["id"])
		var node := HomeFurnishing.instantiate_piece(teil)
		var box := _bounds(node)
		var fixed := box.end.y if HomeCeiling.hangs(m) else box.position.y
		var at := Vector3(box.get_center().x, fixed, box.get_center().z)
		assert_true(at.length() < 0.06, "%s: %s beside its spot" % [teil, at])
		assert_true(box.size.x < float(m["breite"]) + 0.06, "%s: width" % teil)
		assert_true(box.size.z < float(m["tiefe"]) + 0.06, "%s: depth" % teil)
		node.free()
	assert_true(checked >= 130, "checked: %d" % checked)


static func _bounds(node: Node3D) -> AABB:
	var out := AABB()
	for mi: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
		var b := SeatPoint._frame(mi, node) * mi.get_aabb()
		out = b if out.size == Vector3.ZERO else out.merge(b)
	return out


func test_the_older_series_has_points_on_its_cushions() -> void:
	for teil: String in ["stuhl", "sessel", "sofa", "bett"]:
		for grade: String in ["billig", "solide", "luxus"]:
			var id := "%s_%s" % [teil, grade]
			var path := "res://assets/models/innen/moebel/%s.glb" % id
			var piece := (load(path) as PackedScene).instantiate() as Node3D
			var kind := SeatPoint.BED if teil == "bett" else SeatPoint.SEAT
			var at := SeatPoint.of(piece, id, kind)
			assert_true(at != Vector3.INF, "%s has no point" % id)
			assert_true(at.y > 0.35 and at.y < 0.65, "%s: %s" % [id, at])
			piece.free()
