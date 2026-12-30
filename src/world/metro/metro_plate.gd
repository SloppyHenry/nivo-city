class_name MetroPlate
extends Node3D
## Neon plates at the entrance of a station: the name of the station on the edge of the
## roof and the line above it.
## Each is readable from both sides; its origin is the middle of the plate, it faces along z.

const NAME := "res://assets/textures/neon/ubahn_%s.png"
const DEPTH := 0.12
## A little over white, so that the glow of the city takes the tubes up.
const ENERGY := 1.2


## Plate [param width] m wide with the name of [param station]; null if there is no picture.
static func of_station(station: String, width: float) -> MetroPlate:
	return create(NAME % _file_name(station), width)


## Plate with the "U" of line [param line], null if there is no picture.
static func of_line(line: String, width: float) -> MetroPlate:
	return create(NAME % _file_name(line), width)


static func create(path: String, width: float) -> MetroPlate:
	if not ResourceLoader.exists(path):
		return null
	var picture := load(path) as Texture2D
	var size := Vector2(width, width * picture.get_height() / picture.get_width())
	var out := MetroPlate.new()
	out._back(size)
	var sheet := QuadMesh.new()
	sheet.size = size
	var paper := StandardMaterial3D.new()
	paper.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	paper.albedo_texture = picture
	paper.albedo_color = Color(ENERGY, ENERGY, ENERGY)
	paper.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
	sheet.material = paper
	for turn: Basis in _sides():
		out._add(sheet, Transform3D(turn, turn * Vector3(0.0, 0.0, DEPTH * 0.5 + 0.006)))
	return out


## Plate of [param size] m with plain letters, for names without a picture.
static func lettered(text: String, size: Vector2, color: Color) -> MetroPlate:
	var out := MetroPlate.new()
	out._back(size)
	for turn: Basis in _sides():
		var label := Label3D.new()
		label.text = text
		label.font = UiFonts.mono()
		label.font_size = MetroSign.FONT_SIZE
		var wide := (size.x - 0.2) / (maxi(text.length(), 1) * MetroSign.LETTER)
		label.pixel_size = minf(size.y * 0.7, wide) / MetroSign.FONT_SIZE
		label.outline_size = 0
		label.modulate = color
		label.shaded = false
		label.transform = Transform3D(turn, turn * Vector3(0.0, 0.0, DEPTH * 0.5 + 0.01))
		out.add_child(label)
	return out


func height() -> float:
	return ((get_child(0) as MeshInstance3D).mesh as BoxMesh).size.y


static func _file_name(text: String) -> String:
	return text.to_lower().replace(" ", "_")


static func _sides() -> Array[Basis]:
	return [Basis.IDENTITY, Basis(Vector3.UP, PI)]


func _back(size: Vector2) -> void:
	var box := BoxMesh.new()
	box.size = Vector3(size.x, size.y, DEPTH)
	var back := StandardMaterial3D.new()
	back.albedo_color = NeonPalette.METAL_DARK
	box.material = back
	_add(box, Transform3D.IDENTITY)


func _add(mesh: Mesh, xf: Transform3D) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.transform = xf
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
