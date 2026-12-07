class_name VehicleWheels
extends Node3D
## Wheels of all AI cars: one MultiMesh per car type, so every wheel can roll
## (draw calls: one batch per type, not per car). Only cars closer to the camera
## than their type's far-LOD distance get wheels; the far mesh has its own.

## The cars' city; [member traffic] provides the cars every frame.
var traffic: VehicleTraffic = null
## Type -> MultiMeshInstance3D.
var _batches: Dictionary = {}


func setup(p_traffic: VehicleTraffic) -> void:
	traffic = p_traffic


## Transform of wheel [param i] of [param car] in the car frame, rolled by [param spin].
static func wheel_transform(model: VehicleModels.Model, i: int, spin: float) -> Transform3D:
	# Wheel mesh is in GLB orientation (axle on x, front −Z): turn it into the car
	# frame; the right side is turned once more so the hub faces outwards.
	var turn := PI if not model.rad_rechts[i] else 0.0
	var basis := Basis(Vector3.RIGHT, spin) * Basis(Vector3.UP, turn)
	return Transform3D(basis, model.rad_pos[i])


func _process(_delta: float) -> void:
	if traffic == null:
		return
	var cam: Camera3D = get_viewport().get_camera_3d() if get_viewport() != null else null
	var eye: Vector3 = cam.global_position if cam != null else Vector3.INF
	var per_type: Dictionary = {}
	for car: Vehicle in traffic.vehicles:
		if car.model == null or not car.visible:
			continue
		if eye.x != INF and eye.distance_to(car.global_position) > car.model.far_from_m:
			continue
		if not per_type.has(car.typ):
			per_type[car.typ] = []
		(per_type[car.typ] as Array).append(car)
	for typ: StringName in _batches:
		if not per_type.has(typ):
			(_batches[typ] as MultiMeshInstance3D).multimesh.instance_count = 0
	for typ: StringName in per_type:
		_fill(_batch(typ), per_type[typ] as Array)


## Writes all wheels of [param cars] into the type's batch.
func _fill(node: MultiMeshInstance3D, cars: Array) -> void:
	var mm := node.multimesh
	var first: Vehicle = cars[0]
	var n: int = first.model.rad_pos.size()
	if mm.instance_count != n * cars.size():
		mm.instance_count = n * cars.size()
	var k := 0
	for car: Vehicle in cars:
		var xf := car.global_transform
		for i: int in n:
			mm.set_instance_transform(k, xf * wheel_transform(car.model, i, car.wheel_spin))
			k += 1


## The batch of [param typ]; created on first use.
func _batch(typ: StringName) -> MultiMeshInstance3D:
	if _batches.has(typ):
		return _batches[typ]
	var node := MultiMeshInstance3D.new()
	node.name = "Raeder_%s" % typ
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = VehicleModels.model(typ).wheel
	node.multimesh = mm
	node.top_level = true
	add_child(node)
	_batches[typ] = node
	return node
