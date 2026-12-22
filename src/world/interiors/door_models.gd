class_name DoorModels
extends RefCounted
## Doors, door frames and elevator parts as single models (`innen/tueren`), for homes and
## buildings the game generates itself. The authored buildings carry the same parts inside.
## Main thread only (materials).

const DIR := "res://assets/models/innen/tueren/%s.glb"
const HALL := "wohnungstuer_flur"
const HOME := "wohnungstuer_innen"
const LIFT := "aufzugtuer"
const CABIN := "aufzugkabine"
const FRAME := "zarge_zimmer"
const WIDE_FRAME := "zarge_durchgang"
## The door frame stands out this far from the wall on both sides (`tueren_bau.py`, `VOR`).
const FRAME_OUT := 0.025
## Extra of a leaf: middle of its plate field from the hinge (Blender axes, m).
const PLATE := "schild_m"
const FONT_SIZE := 40
const PIXEL := 0.004

static var _scenes: Dictionary = {}


## New node of model [param id], materials tuned for indoors.
static func make(id: String) -> Node3D:
	if not _scenes.has(id):
		_scenes[id] = load(DIR % id)
	var node := (_scenes[id] as PackedScene).instantiate() as Node3D
	InteriorLook.tune_node(node)
	for mi: Node in node.find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return node


## The part of [param node] whose name ends in [param suffix]; null if none.
static func part(node: Node, suffix: String) -> MeshInstance3D:
	for mi: Node in node.find_children("*", "MeshInstance3D", true, false):
		if String(mi.name).ends_with(suffix):
			return mi as MeshInstance3D
	return null


## Middle of the plate field of [param leaf] in Godot axes, [constant Vector3.INF] without one.
static func plate_of(leaf: Node) -> Vector3:
	var raw: Variant = GlbMeta.extras(leaf).get(PLATE)
	if not raw is Array or (raw as Array).size() != 3:
		return Vector3.INF
	return Vector3(float(raw[0]), float(raw[2]), -float(raw[1]))


## Text [param text] on a plate field, facing [param out].
static func plate(text: String, color: Color, out: Vector3) -> Label3D:
	var label := Label3D.new()
	label.text = text
	label.font_size = FONT_SIZE
	label.pixel_size = PIXEL
	label.modulate = color
	label.outline_modulate = NeonPalette.NIGHT_SKY
	label.rotation.y = atan2(out.x, out.z)
	return label


## Frame without a leaf for an opening [param width] x [param height] in a wall [param wall]
## thick; origin: middle of the opening on the floor, the wall runs along x.
static func frame(width: float, height: float, wall: float) -> Node3D:
	var node := make(WIDE_FRAME if width > 1.9 else FRAME)
	var ex := GlbMeta.extras(node)
	var built := Vector3(float(ex["breite_m"]), float(ex["hoehe_m"]), float(ex["wand_m"]))
	var deep := (wall * 0.5 + FRAME_OUT) / (built.z * 0.5 + FRAME_OUT)
	for side: float in [-1.0, 1.0]:
		var post := part(node, "_pfosten_l" if side < 0.0 else "_pfosten_r")
		post.position.x = side * width * 0.5
		post.scale = Vector3(1.0, height / built.y, deep)
	var head := part(node, "_sturz")
	head.position.y = height
	head.scale = Vector3(width / built.x, 1.0, deep)
	return node
