class_name MetroSign
extends Node3D
## Lit direction sign, readable from both sides, one row per text. Its origin is the middle of
## the upper edge, it faces along z.

const ROW := 0.4
const DEPTH := 0.1
const FONT_SIZE := 48
## Width of a letter of the mono font as a share of its size, and the largest letters (m).
const LETTER := 0.62
const TALLEST := 0.26


static func create(rows: PackedStringArray, width: float) -> MetroSign:
	var out := MetroSign.new()
	var box := BoxMesh.new()
	box.size = Vector3(width, ROW * rows.size(), DEPTH)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = NeonPalette.METAL_DARK
	box.material = mat
	var plate := MeshInstance3D.new()
	plate.mesh = box
	plate.position.y = -box.size.y * 0.5
	plate.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	out.add_child(plate)
	for i: int in rows.size():
		for side: float in [-1.0, 1.0]:
			out._row(rows[i], Vector3(0.0, -ROW * (i + 0.5), side * (DEPTH * 0.5 + 0.01)), width)
	return out


func _row(text: String, at: Vector3, width: float) -> void:
	var label := Label3D.new()
	label.text = text
	label.font = UiFonts.mono()
	label.font_size = FONT_SIZE
	var tall := minf(TALLEST, (width - 0.2) / (maxi(text.length(), 1) * LETTER))
	label.pixel_size = tall / FONT_SIZE
	label.outline_size = 0
	label.modulate = NeonPalette.SNOW
	label.shaded = false
	label.position = at
	label.rotation.y = 0.0 if at.z > 0.0 else PI
	add_child(label)
