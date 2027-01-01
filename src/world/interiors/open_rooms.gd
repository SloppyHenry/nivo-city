class_name OpenRooms
extends RefCounted
## Houses whose room behind the street door is loaded right now ([InteriorStreamer]). Their door
## leaves and shop panes are clear, so one looks into the real room; only these doors open. All
## other houses show a picture of a room behind closed glass.

signal changed

## Shader global with x and z of up to two such houses (`shop_room.gdshaderinc`).
const GLOBAL := &"open_rooms"
const NONE := Vector4(1.0e6, 1.0e6, 1.0e6, 1.0e6)
## A house is found again within this distance (m).
const SAME := 0.05

## Tells the doors of the city that a room has come or gone.
static var news := OpenRooms.new()
static var _houses: PackedVector2Array = []


## The room of the house at [param origin] is there.
static func put(origin: Vector3) -> void:
	if not has(origin):
		_houses.append(Vector2(origin.x, origin.z))
		_tell()


## [param room] stands in its house; [param in_city]: behind a street door, not a place apart.
static func watch(room: Node3D, in_city: bool) -> void:
	if in_city:
		put(room.position)
		room.tree_exiting.connect(drop.bind(room.position), CONNECT_ONE_SHOT)


static func drop(origin: Vector3) -> void:
	var i := _find(origin)
	if i >= 0:
		_houses.remove_at(i)
		_tell()


static func has(origin: Vector3) -> bool:
	return _find(origin) >= 0


static func _find(origin: Vector3) -> int:
	for i: int in _houses.size():
		if _houses[i].distance_to(Vector2(origin.x, origin.z)) < SAME:
			return i
	return -1


static func _tell() -> void:
	var at := NONE
	# The newest ones: more than two are only loaded for a moment.
	for k: int in mini(2, _houses.size()):
		var p := _houses[_houses.size() - 1 - k]
		at[k * 2] = p.x
		at[k * 2 + 1] = p.y
	RenderingServer.global_shader_parameter_set(GLOBAL, at)
	news.changed.emit()
