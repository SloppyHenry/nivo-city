class_name RideCabin
extends Node3D
## A cabin of the big wheel seen from close by: hull, panes, doors that open, and on request
## its floor and walls for the figure. [BigWheel] keeps a few and moves them to the nearest places.

const WALL_H := 2.4
const WALL_T := 0.12
const FLOOR_T := 0.2
## Half of the doorway as an angle around the middle (degrees), and pieces of wall between.
const DOORWAY := 15.5
const PIECES := 7

var index := -1
var _doors: Array[RidePart] = []
var _body: AnimatableBody3D = null
var _gates: Array[CollisionShape3D] = []


## [param model]: a node `traeger_01` that this cabin takes over; [param ways]: part name -> its
## description.
func build(model: Node3D, ways: Dictionary) -> void:
	for part: Node in model.get_children():
		var mi := part as MeshInstance3D
		if mi == null:
			continue
		model.remove_child(mi)
		mi.owner = null
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
		var way: Dictionary = ways.get(mi.name.replace("traeger_01", "traeger_NN"), {})
		if not way.is_empty():
			_doors.append(RidePart.of(mi, way))


func open(share: float) -> void:
	for d: RidePart in _doors:
		d.put(share)
	for g: CollisionShape3D in _gates:
		g.disabled = share > 0.9


## Gives the cabin a floor and walls, or takes them away.
func set_solid(on: bool, floor_y: float, radius: float) -> void:
	if on == (_body != null):
		return
	if not on:
		_body.queue_free()
		_body = null
		_gates.clear()
		return
	_body = AnimatableBody3D.new()
	_body.sync_to_physics = false
	var plate := CylinderShape3D.new()
	plate.radius = radius
	plate.height = FLOOR_T
	_add(plate, Transform3D(Basis(), Vector3(0.0, floor_y - FLOOR_T * 0.5, 0.0)))
	var wide := (180.0 - 2.0 * DOORWAY) / PIECES
	for side: int in 2:
		var gate := _wall(180.0 * side, DOORWAY * 2.0, floor_y, radius)
		gate.disabled = true
		_gates.append(gate)
		for i: int in PIECES:
			_wall(180.0 * side + DOORWAY + (i + 0.5) * wide, wide, floor_y, radius)
	add_child(_body)


## A flat piece of wall [param wide] degrees wide at [param angle] from the front.
func _wall(angle: float, wide: float, floor_y: float, radius: float) -> CollisionShape3D:
	var box := BoxShape3D.new()
	box.size = Vector3(2.0 * radius * tan(deg_to_rad(wide * 0.5)), WALL_H, WALL_T)
	var turn := Basis(Vector3.UP, deg_to_rad(angle))
	var at := turn * Vector3(0.0, floor_y + WALL_H * 0.5, radius + WALL_T * 0.5)
	return _add(box, Transform3D(turn, at))


func _add(shape: Shape3D, at: Transform3D) -> CollisionShape3D:
	var cs := CollisionShape3D.new()
	cs.shape = shape
	cs.transform = at
	_body.add_child(cs)
	return cs
