class_name LedWall
extends MeshInstance3D
## An LED wall of a club or stage with moving pictures. Place and size come from the list of the
## house (`flaechen`, next to its lamps), pictures and movements from `LightShowNative`
## (native/rust/src/show/screen.rs).

const SHADER := preload("res://src/game/night/show/led_wall.gdshader")
const PATH := "res://assets/textures/led/%s_%s.png"
## The four layered pictures, then the films ([constant FILM] and their name).
const PICTURES: Array[String] = [
	"wellen",
	"tunnel",
	"kugel",
	"skyline",
	"film_tanz",
	"film_kassette",
	"film_quallen",
	"film_fahrt"
]
const FILM := "film_"
const FILM_PATH := "res://assets/textures/led/%s.webp"
const LAYERS: Dictionary[StringName, String] = {
	&"ground": "1_grund", &"pattern": "2_muster", &"figure": "3_figur"
}
## Pictures whose figure turns; the moon of the skyline stands still.
const TURNING: Array[String] = ["tunnel"]
const STILL: Array[String] = ["skyline"]
const CASE_M := 0.12
## Brightness changes at most this fast (1/s), also when somebody at a desk switches it.
const FADE_PER_S := 0.8

var _mat := ShaderMaterial.new()
var _shown := Vector2i(-1, -1)
var _bright := 0.0


## A wall from one entry of `flaechen`: `pos` (m, Blender axes of the house), `rot` (degrees
## around the vertical, 0 = facing the street), `breite`, `hoehe`.
static func of(entry: Dictionary) -> LedWall:
	var wall := LedWall.new()
	var at: Array = entry["pos"]
	wall.position = Vector3(float(at[0]), float(at[2]), -float(at[1]))
	wall.rotation.y = deg_to_rad(float(entry.get("rot", 0.0)) + 180.0)
	wall._build(Vector2(float(entry["breite"]), float(entry["hoehe"])))
	return wall


func _build(size: Vector2) -> void:
	name = "LedWand"
	var quad := QuadMesh.new()
	quad.size = size
	mesh = quad
	_mat.shader = SHADER
	_mat.set_shader_parameter(&"aspect", size.x / size.y)
	material_override = _mat
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var case := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(size.x + CASE_M, size.y + CASE_M, CASE_M)
	var dark := StandardMaterial3D.new()
	dark.albedo_color = NeonPalette.METAL_DARK
	box.material = dark
	case.mesh = box
	case.position.z = -CASE_M * 0.5 - 0.01
	add_child(case)


## Shows [param now], the numbers of `Screen` in screen.rs.
func show_now(now: PackedFloat32Array, delta: float) -> void:
	var pictures := Vector2i(int(now[0]), int(now[1]))
	if pictures != _shown:
		_shown = pictures
		_load(PICTURES[pictures.x], "")
		_load(PICTURES[pictures.y], "_before")
	_bright = move_toward(_bright, now[7], FADE_PER_S * delta)
	var way := _way(PICTURES[pictures.x], now)
	var old := _way(PICTURES[pictures.y], now)
	_mat.set_shader_parameter(&"fade", now[2])
	_mat.set_shader_parameter(&"drift", now[3])
	_mat.set_shader_parameter(&"figure_way", Vector4(way.x, way.y, old.x, old.y))
	_mat.set_shader_parameter(&"figure_size", now[6])
	_mat.set_shader_parameter(&"bright", _bright)
	_mat.set_shader_parameter(&"frame", now[8])


## Turn and height of the figure of [param picture].
static func _way(picture: String, now: PackedFloat32Array) -> Vector2:
	if TURNING.has(picture):
		return Vector2(now[4], 0.0)
	return Vector2.ZERO if STILL.has(picture) else Vector2(0.0, now[5])


func _load(picture: String, which: String) -> void:
	var film := picture.begins_with(FILM)
	_mat.set_shader_parameter(&"film" + which, film)
	if film:
		_mat.set_shader_parameter(&"ground" + which, load(FILM_PATH % picture))
		return
	for layer: StringName in LAYERS:
		var path := PATH % [picture, LAYERS[layer]]
		var image: Texture2D = load(path) if ResourceLoader.exists(path) else null
		_mat.set_shader_parameter(layer + which, image)
