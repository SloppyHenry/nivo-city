class_name WheelScreen
extends Node3D
## The screen at the desk of a big wheel that says how it runs: the painted picture gives way to
## the real values.

const PICTURE := "vx_bild_fg_schirm_werte"
const NAMES := "BETRIEB\nTempo\nTüren\nSchranken\nLichtprogramm\nNot-Halt"
const FONT := 40
## Lines of text over the height of the screen, a little air included.
const LINES := 9.5
const GAP := 0.006

var _names := Label3D.new()
var _values := Label3D.new()


## Takes over the picture of [param mi]; null if it has none.
static func on(mi: MeshInstance3D) -> WheelScreen:
	for s: int in mi.mesh.get_surface_count():
		var mat := mi.mesh.surface_get_material(s)
		if mat != null and mat.resource_name.begins_with(PICTURE):
			var out := WheelScreen.new()
			out._build(mi.mesh.surface_get_arrays(s))
			var dark := StandardMaterial3D.new()
			dark.albedo_color = NeonPalette.SIGN_PANEL
			mi.set_surface_override_material(s, dark)
			mi.add_child(out)
			return out
	return null


func _build(arrays: Array) -> void:
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var corner := {}
	for i: int in points.size():
		corner[uv[i].round()] = points[i]
	var right := (corner[Vector2(1, 1)] - corner[Vector2(0, 1)]) as Vector3
	var up := (corner[Vector2(0, 0)] - corner[Vector2(0, 1)]) as Vector3
	var y := up.normalized()
	var z := right.cross(up).normalized()
	basis = Basis(y.cross(z), y, z)
	position = (corner[Vector2(0, 0)] as Vector3) + z * GAP
	var pad := up.length() * 0.06
	for l: Label3D in [_names, _values]:
		l.font_size = FONT
		l.outline_size = 0
		l.pixel_size = up.length() / LINES / FONT
		l.vertical_alignment = VERTICAL_ALIGNMENT_TOP
		l.double_sided = false
		l.position = Vector3(pad, -pad, 0.0)
		l.visibility_range_end = WheelDesk.SHOW_M
		add_child(l)
	_names.text = NAMES
	_names.modulate = NeonPalette.WINDOW_CREAM
	_names.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_values.modulate = NeonPalette.WINDOW_COOL
	_values.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_values.position.x = right.length() - pad


## Shows [param news] ([method RideState.of]) and [param pose] ([method RideState.pose]).
func show_state(news: Dictionary, pose: PackedFloat64Array) -> void:
	var wheel: Dictionary = news.get("rad", {})
	var lines := PackedStringArray(
		[
			"",
			("%.2f m/s" % pose[1]).replace(".", ","),
			"zu" if pose[2] <= 0.0 else "offen",
			"offen" if bool(news.get("schranken", true)) else "zu",
			str(int(news.get("licht", 0)) + 1),
			"gedrückt" if bool(wheel.get("emergency", false)) else "frei",
		]
	)
	var text := "\n".join(lines)
	if text != _values.text:
		_values.text = text
