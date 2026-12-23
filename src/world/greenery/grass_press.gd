class_name GrassPress
extends RefCounted
## Cars, walkers and players in the grass: hands those near the camera to Rust, which keeps the
## map of pressed blades (`CityGroundNative.pressed`), and gives it to the grass shader.
## Everyone who leaves tracks in the snow counts ([SnowTrails] groups).

const UPDATE_S := 0.04
## Higher or lower than this over the grass means a bridge, a tunnel or a jump (m).
const LEVEL_M := 1.2
## Half width and half length of a walker, and of a car without model data (m).
const FEET := Vector2(0.28, 0.28)
const CAR := Vector2(0.9, 2.1)

var _picture: Image = null
var _texture: ImageTexture = null
var _wait := 0.0


## Blank map in [param mat].
func setup(mat: ShaderMaterial, size: Vector2) -> void:
	_picture = Image.create_empty(int(size.x), int(size.x), false, Image.FORMAT_RGBA8)
	_picture.fill(Color8(128, 128, 0))
	_texture = ImageTexture.create_from_image(_picture)
	mat.set_shader_parameter("press_map", _texture)
	mat.set_shader_parameter("press_span", size.y)


## One frame around [param at] (xz) with the ground at [param y]; [param reach] in m.
func update(delta: float, field: RefCounted, tree: SceneTree, at: Vector3, reach: float) -> void:
	_wait -= delta
	if _wait > 0.0 or _texture == null:
		return
	var dt := UPDATE_S - _wait
	_wait = UPDATE_S
	var bodies := PackedFloat32Array()
	for n: Node in tree.get_nodes_in_group(SnowTrails.CARS):
		_add(bodies, n as Node3D, at, reach, true)
	for n: Node in tree.get_nodes_in_group(SnowTrails.FEET):
		_add(bodies, n as Node3D, at, reach, false)
	var bytes: PackedByteArray = field.call(&"pressed", dt, Vector2(at.x, at.z), bodies)
	if bytes.is_empty():
		return
	_picture.set_data(_picture.get_width(), _picture.get_height(), false, Image.FORMAT_RGBA8, bytes)
	_texture.update(_picture)


static func _add(
	out: PackedFloat32Array, body: Node3D, at: Vector3, reach: float, car: bool
) -> void:
	if body == null or not body.is_visible_in_tree():
		return
	var half := FEET
	if car:
		var model := body.get(&"model") as VehicleModels.Model
		half = CAR if model == null else Vector2(model.breite_m, model.laenge_m) * 0.5
	out.append_array(row(body.global_transform, half, at, reach))


## Numbers for Rust of a body at [param where]; empty if it does not touch the grass around
## [param at] (y = ground).
static func row(where: Transform3D, half: Vector2, at: Vector3, reach: float) -> PackedFloat32Array:
	var p := where.origin
	if absf(p.y - at.y) > LEVEL_M or Vector2(p.x - at.x, p.z - at.z).length() > reach:
		return PackedFloat32Array()
	var ahead := Vector2(where.basis.z.x, where.basis.z.z).normalized()
	return PackedFloat32Array([p.x, p.z, ahead.x, ahead.y, half.x, half.y])
