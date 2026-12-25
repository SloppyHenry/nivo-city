class_name MetroPlate
extends Node3D
## Neon plates at the entrance of a station: the line on the post, the name over the stairs.
## Each is readable from both sides; its origin is the middle of the plate, it faces along z.

const LINE := "res://assets/textures/neon/ubahn_u1.png"
const NAME := "res://assets/textures/neon/ubahn_%s.png"
const DEPTH := 0.12
## A little over white, so that the glow of the city takes the tubes up.
const ENERGY := 1.2


## Plate [param width] m wide with the name of [param station]; null if there is no picture.
static func of_station(station: String, width: float) -> MetroPlate:
	return create(NAME % station.to_lower().replace(" ", "_"), width)


static func create(path: String, width: float) -> MetroPlate:
	if not ResourceLoader.exists(path):
		return null
	var picture := load(path) as Texture2D
	var size := Vector2(width, width * picture.get_height() / picture.get_width())
	var out := MetroPlate.new()
	var box := BoxMesh.new()
	box.size = Vector3(size.x, size.y, DEPTH)
	var back := StandardMaterial3D.new()
	back.albedo_color = NeonPalette.METAL_DARK
	box.material = back
	out._add(box, Transform3D.IDENTITY)
	var sheet := QuadMesh.new()
	sheet.size = size
	var paper := StandardMaterial3D.new()
	paper.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	paper.albedo_texture = picture
	paper.albedo_color = Color(ENERGY, ENERGY, ENERGY)
	paper.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
	sheet.material = paper
	for side: float in [0.0, PI]:
		var turn := Basis(Vector3.UP, side)
		out._add(sheet, Transform3D(turn, turn * Vector3(0.0, 0.0, DEPTH * 0.5 + 0.006)))
	return out


func height() -> float:
	return ((get_child(0) as MeshInstance3D).mesh as BoxMesh).size.y


func _add(mesh: Mesh, xf: Transform3D) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.transform = xf
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
