class_name NightHands
extends RefCounted
## What a figure holds in a pub clip (glass, cue, shaker …), as the attachment file of the
## clips says ([constant FILE]): bone, place, scale and when it shows.

const DIR := "res://assets/models/innen/nachtleben/"
const FILE := DIR + "befestigung.json"
## The same for people at work ([StaffLife]).
const WORK_DIR := "res://assets/models/innen/arbeit/"
## Beyond this distance (m) nobody sees what is in the hand.
const SEEN_M := 30.0

## What a ware of the counters looks like in the hand; others as on the shelf ([StoreShapes]).
const WARES: Dictionary = {
	"cocktail": DIR + "hand_cocktail.glb",
	"limo": DIR + "hand_dose.glb",
	"bier": DIR + "hand_bierglas.glb",
	"wasser": DIR + "hand_flasche.glb",
	"pommes": "res://assets/models/waren/pommes.glb",
	"currywurst": DIR + "hand_gabel.glb",
}

static var _data: Dictionary = {}

var _clip := ""
## Ware in the hand instead of the glass ([constant WARES]).
var _ware := ""
## {node, from, to}: visible between these seconds of the clip.
var _parts: Array[Dictionary] = []


## Puts the parts of [param clip] into the hands of [param sk]; "" empties them. With [param ware]
## the hand holds that instead of the glass.
func show_clip(sk: Skeleton3D, clip: String, ware := "") -> void:
	if (
		clip == _clip
		and ware == _ware
		and (_parts.is_empty() or is_instance_valid(_parts[0]["node"]))
	):
		return
	_clip = clip
	_ware = ware
	for p: Dictionary in _parts:
		if is_instance_valid(p["node"]):
			(p["node"] as Node).queue_free()
	_parts.clear()
	if sk == null or clip.is_empty():
		return
	for part: Dictionary in entry(clip).get("teile", []):
		_attach(sk, part)


## Shows and hides the parts at second [param t] of the clip.
func at(t: float) -> void:
	for p: Dictionary in _parts:
		if is_instance_valid(p["node"]):
			(p["node"] as Node3D).visible = t >= float(p["from"]) and t <= float(p["to"])


## The clip's entry {dauer_s, schleife, sitzt, teile}; {} if unknown.
static func entry(clip: String) -> Dictionary:
	if _data.is_empty():
		for dir: String in [DIR, WORK_DIR]:
			_data.merge(_clips_in(dir))
	return _data.get(clip, {})


## The clips of the attachment file in [param dir], every part with the file of its model.
static func _clips_in(dir: String) -> Dictionary:
	var file := dir + FILE.get_file()
	var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(file))
	var clips: Dictionary = (raw as Dictionary).get("clips", {}) if raw is Dictionary else {}
	for clip: String in clips:
		for part: Dictionary in clips[clip].get("teile", []):
			part["datei"] = dir + str(part["teil"]) + ".glb"
	return clips


func _attach(sk: Skeleton3D, part: Dictionary) -> void:
	var file := str(part["datei"])
	var size := StoreRules.size(_ware) if not _ware in WARES else {}
	var node := _bought(size) if not size.is_empty() else _model(WARES.get(_ware, file))
	if node == null or sk.find_bone(str(part["knochen"])) < 0:
		return
	var hand := BoneAttachment3D.new()
	hand.bone_name = str(part["knochen"])
	sk.add_child(hand)
	var arm := V2CitizenBody._arm_scale(sk)
	var o: Array = part["ort_m"]
	var q: Array = part["drehung_xyzw"]
	node.position = Vector3(o[0], o[1], o[2]) / arm
	node.quaternion = Quaternion(q[0], q[1], q[2], q[3]).normalized()
	node.scale = Vector3.ONE * float(part["massstab"]) / arm
	if not size.is_empty():
		node.scale = Vector3.ONE / arm
	hand.add_child(node)
	for m: Node in node.find_children("*", "MeshInstance3D", true, false):
		var mesh := m as MeshInstance3D
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		VisibilityFade.apply(mesh, SEEN_M, 4.0)
	var from: Variant = part.get("sichtbar_ab_s")
	var to: Variant = part.get("sichtbar_bis_s")
	(
		_parts
		. append(
			{
				"node": hand,
				"from": 0.0 if from == null else float(from),
				"to": INF if to == null else float(to),
			}
		)
	)


static func _model(path: String) -> Node3D:
	var packed := load(path) as PackedScene
	return packed.instantiate() as Node3D if packed != null else null


## A bought thing the way it stood on the shelf.
func _bought(size: Dictionary) -> Node3D:
	var node := MeshInstance3D.new()
	node.mesh = StoreShapes.mesh_of({"id": _ware}, size)
	return node
