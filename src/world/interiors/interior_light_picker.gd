class_name InteriorLightPicker
extends Node
## Lights only the nearest lights of a floor that has more than may be lit at once
## ([method InteriorLights.nearest]). They fade: one goes on when another one is out, so there
## are never more than that. Main thread only.

## Seconds between two choices, and for a light to go on or out.
const EVERY := 0.2
const FADE := 0.5

## Feet of the figure (space of the floor); without it the camera counts.
var figure := Vector3.INF

var _lights: Array[OmniLight3D] = []
var _boxes: Array[AABB] = []
var _full: Array[float] = []
var _share: Array[float] = []
var _most := 0
var _wanted: PackedInt32Array = []
var _next := 0.0
var _started := false


## New picker for [param lights] below [param floor_node] whose rooms are [param boxes];
## null if all of them may be lit.
static func hang(
	lights: Array[OmniLight3D], boxes: Array[AABB], most: int, floor_node: Node3D
) -> InteriorLightPicker:
	if lights.size() <= most:
		return null
	var node := InteriorLightPicker.new()
	node.name = "Lichtwahl"
	node._lights = lights
	node._boxes = boxes
	node._most = most
	for light: OmniLight3D in lights:
		node._full.append(light.light_energy)
		node._share.append(0.0)
		light.visible = false
	floor_node.add_child(node)
	return node


func _process(delta: float) -> void:
	_next -= delta
	if _next <= 0.0 or not _started:
		var at := _place()
		if not at.is_finite():
			return
		_next = EVERY
		_wanted = InteriorLights.nearest(_boxes, at, _most, _wanted)
	step(delta if _started else FADE)
	_started = true


## Moves all lights on by [param delta] seconds.
func step(delta: float) -> void:
	var on := 0
	for i: int in _lights.size():
		if _share[i] > 0.0 and not _wanted.has(i):
			_set_share(i, move_toward(_share[i], 0.0, delta / FADE))
		if _share[i] > 0.0:
			on += 1
	for i: int in _wanted:
		if _share[i] == 0.0:
			if on >= _most:
				continue
			on += 1
		if _share[i] < 1.0:
			_set_share(i, move_toward(_share[i], 1.0, delta / FADE))


func _set_share(i: int, share: float) -> void:
	_share[i] = share
	_lights[i].light_energy = _full[i] * share
	_lights[i].visible = share > 0.0


func _place() -> Vector3:
	if figure.is_finite():
		return figure
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return Vector3.INF
	var to_floor := (get_parent() as Node3D).global_transform.affine_inverse()
	return to_floor * cam.global_position + Vector3.DOWN * InteriorLights.FIGURE
