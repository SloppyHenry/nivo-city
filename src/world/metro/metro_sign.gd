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
## Two rods up to the ceiling: radius, distance from the ends of the sign, plate they end in (m).
const ROD := 0.022
const ROD_INSET := 0.45
const PLATE := Vector3(0.2, 0.03, 0.2)


## [param hang]: way up to the ceiling (m), 0 without rods.
static func create(rows: PackedStringArray, width: float, hang := 0.0) -> MetroSign:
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
	if hang > 0.0:
		for side: float in [-1.0, 1.0]:
			out._rod(side * (width * 0.5 - ROD_INSET), hang, mat)
	for i: int in rows.size():
		for side: float in [-1.0, 1.0]:
			out._row(rows[i], Vector3(0.0, -ROW * (i + 0.5), side * (DEPTH * 0.5 + 0.01)), width)
	return out


func _rod(x: float, long: float, mat: Material) -> void:
	var rod := CylinderMesh.new()
	rod.top_radius = ROD
	rod.bottom_radius = ROD
	rod.height = long
	rod.radial_segments = 8
	rod.rings = 0
	var foot := BoxMesh.new()
	foot.size = PLATE
	for part: Array in [[rod, long * 0.5], [foot, long - PLATE.y * 0.5]]:
		var mi := MeshInstance3D.new()
		mi.mesh = part[0]
		mi.material_override = mat
		mi.position = Vector3(x, part[1], 0.0)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)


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
