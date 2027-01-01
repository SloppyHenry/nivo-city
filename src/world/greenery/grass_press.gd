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


## One frame around [param at] (xz); [param reach] in m. [param ground] gives the height of the
## ground at a place (xz), NAN where there is none.
func update(
	delta: float, field: RefCounted, tree: SceneTree, at: Vector2, reach: float, ground: Callable
) -> void:
	_wait -= delta
	if _wait > 0.0 or _texture == null:
		return
	var dt := UPDATE_S - _wait
	_wait = UPDATE_S
	var bodies := PackedFloat32Array()
	for n: Node in tree.get_nodes_in_group(SnowTrails.CARS):
		_add(bodies, n as Node3D, at, reach, ground, CAR)
	for n: Node in tree.get_nodes_in_group(SnowTrails.FEET):
		_add(bodies, n as Node3D, at, reach, ground, FEET)
	var bytes: PackedByteArray = field.call(&"pressed", dt, at, bodies)
	if bytes.is_empty():
		return
	_picture.set_data(_picture.get_width(), _picture.get_height(), false, Image.FORMAT_RGBA8, bytes)
	_texture.update(_picture)


static func _add(
	out: PackedFloat32Array,
	body: Node3D,
	at: Vector2,
	reach: float,
	ground: Callable,
	half: Vector2
) -> void:
	if body == null or not body.is_visible_in_tree():
		return
	var p := body.global_position
	if Vector2(p.x, p.z).distance_to(at) > reach:
		return
	var model := body.get(&"model") as VehicleModels.Model if half == CAR else null
	if model != null:
		half = Vector2(model.breite_m, model.laenge_m) * 0.5
	out.append_array(row_on(body.global_transform, half, ground))


## [method row] with the ground right below the body: on a hill the camera stands higher.
static func row_on(where: Transform3D, half: Vector2, ground: Callable) -> PackedFloat32Array:
	return row(where, half, ground.call(Vector2(where.origin.x, where.origin.z)) as float)


## Numbers for Rust of a body at [param where] over ground at height [param ground]; empty if it
## does not touch the grass.
static func row(where: Transform3D, half: Vector2, ground: float) -> PackedFloat32Array:
	var p := where.origin
	if is_nan(ground) or absf(p.y - ground) > LEVEL_M:
		return PackedFloat32Array()
	var ahead := Vector2(where.basis.z.x, where.basis.z.z).normalized()
	return PackedFloat32Array([p.x, p.z, ahead.x, ahead.y, half.x, half.y])
