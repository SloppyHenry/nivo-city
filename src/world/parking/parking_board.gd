class_name ParkingBoard
extends Node3D
## Number of free bays on the sign of a car park, on one or both sides of the panel that the
## model names in `anzeige_json` (Blender metres).

const FAR_M := 110.0
const FREE_COLOR := Color(0.35, 1.0, 0.5)
const FULL_COLOR := Color(1.0, 0.32, 0.26)
const FULL_TEXT := "VOLL"
const PIXEL := 0.0052
const FONT_SIZE := 88
## The letters stand this far in front of the panel (m).
const GAP := 0.012

var _labels: Array[Label3D] = []


## Text on the panel [param raw] of the sign at [param xf]; null if the sign has none.
static func create(raw: Variant, xf: Transform3D) -> ParkingBoard:
	var data: Variant = JSON.parse_string(raw) if raw is String and not raw.is_empty() else raw
	if not data is Dictionary:
		return null
	var out := ParkingBoard.new()
	out.transform = xf
	var mid: Array = data["mitte"]
	var up := float(mid[2])
	var front := float(mid[1]) + GAP
	var width := float(data["breite"])
	out._add(Vector3(float(mid[0]), up, -front), PI, width)
	if bool(data.get("beidseitig", false)):
		out._add(Vector3(float(mid[0]), up, front), 0.0, width)
	return out


func _add(at: Vector3, turn: float, width: float) -> void:
	var label := Label3D.new()
	label.font = UiFonts.mono()
	label.font_size = FONT_SIZE
	label.pixel_size = PIXEL
	label.outline_size = 0
	label.width = width / PIXEL
	label.shaded = false
	label.double_sided = false
	label.position = at
	label.rotation.y = turn
	label.visibility_range_end = FAR_M
	add_child(label)
	_labels.append(label)


## [param free] bays are left.
func show_free(free: int) -> void:
	for label: Label3D in _labels:
		label.text = str(free) if free > 0 else FULL_TEXT
		label.modulate = FREE_COLOR if free > 0 else FULL_COLOR


func text() -> String:
	return "" if _labels.is_empty() else _labels[0].text
