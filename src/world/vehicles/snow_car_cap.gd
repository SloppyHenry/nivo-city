class_name SnowCarCap
extends MeshInstance3D
## Snow on a car ([SnowCaps] in vehicle mode: roof, bonnet, boot; no glass,
## lights or wheels). While the car drives the snow blows off down to a thin
## rest; standing still it settles again slowly. Sets the instance parameter
## snow_keep of snow_cap_car.gdshader.

## Above this speed (m/s) the snow blows off.
const MOVING := 1.5
## What stays on a driving car.
const REST := 0.12
## Seconds to blow off from full and to settle back to full.
const BLOW_S := 6.0
const SETTLE_S := 120.0
## Smallest change of [member keep] worth a new shader value.
const STEP := 0.002

var keep := REST
var _shown := -1.0
var _last := Vector3.INF
var _parked := false


## Adds the cap of [param body] (a car body mesh in the car frame) under
## [param car] once it is built; [param parked] cars start fully covered.
static func attach(car: Node3D, body: Mesh, far_m: float, parked := false) -> void:
	SnowCaps.request(
		body,
		func(caps: ArrayMesh) -> void:
			if caps == null or not is_instance_valid(car):
				return
			var cap := SnowCarCap.new()
			cap.name = "Schnee"
			cap.mesh = caps
			cap.visibility_range_end = far_m
			cap.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			cap.keep = 1.0 if parked else REST
			cap._parked = parked
			SnowShelter.skip(cap)
			car.add_child(cap)
			cap.set_instance_shader_parameter(&"snow_keep", cap.keep)
			SnowCapSwitch.add(cap),
		SnowCaps.VEHICLE,
		car
	)


## Snow of many parked cars as one mesh under [param cell]: [param parts] are
## pairs [car body mesh, Transform3D]. The caps come per car type from the
## shared cache (worker thread); the cell merges them once all are there.
static func attach_merged(cell: Node3D, parts: Array, far_m: float) -> void:
	if parts.is_empty():
		return
	var caps := {}
	var left := [parts.size()]
	for p: Array in parts:
		var body: Mesh = p[0]
		SnowCaps.request(
			body,
			func(cap: ArrayMesh) -> void:
				caps[body.get_instance_id()] = cap
				left[0] -= 1
				if left[0] == 0 and is_instance_valid(cell):
					_merge_into(cell, parts, caps, far_m),
			SnowCaps.VEHICLE,
			cell
		)


## Puts the caps together on a worker thread, then adds them.
static func _merge_into(cell: Node3D, parts: Array, caps: Dictionary, far_m: float) -> void:
	var pieces: Array = []
	for p: Array in parts:
		var cap: ArrayMesh = caps.get((p[0] as Mesh).get_instance_id())
		if cap != null:
			pieces.append([SnowCapQueue.car_arrays(cap), p[1]])
	if pieces.is_empty():
		return
	var id := cell.get_instance_id()
	var task := [-1]
	task[0] = WorkerThreadPool.add_task(
		func() -> void:
			var arrays := merged(pieces)
			(
				(func() -> void:
					WorkerThreadPool.wait_for_task_completion(int(task[0]))
					SnowCapQueue.show_soon(_add_merged.bind(id, arrays, far_m)))
				. call_deferred()
			)
	)


## One surface from [param pieces], pairs [mesh arrays, Transform3D]. Runs on worker threads.
static func merged(pieces: Array) -> Array:
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var uv2s := PackedVector2Array()
	for p: Array in pieces:
		var from: Array = p[0]
		var at: Transform3D = p[1]
		verts.append_array(at * (from[Mesh.ARRAY_VERTEX] as PackedVector3Array))
		var turn := Transform3D(at.basis.orthonormalized(), Vector3.ZERO)
		normals.append_array(turn * (from[Mesh.ARRAY_NORMAL] as PackedVector3Array))
		uvs.append_array(from[Mesh.ARRAY_TEX_UV] as PackedVector2Array)
		uv2s.append_array(from[Mesh.ARRAY_TEX_UV2] as PackedVector2Array)
	var out: Array = []
	out.resize(Mesh.ARRAY_MAX)
	out[Mesh.ARRAY_VERTEX] = verts
	out[Mesh.ARRAY_NORMAL] = normals
	out[Mesh.ARRAY_TEX_UV] = uvs
	out[Mesh.ARRAY_TEX_UV2] = uv2s
	return out


static func _add_merged(cell_id: int, arrays: Array, far_m: float) -> void:
	if not is_instance_id_valid(cell_id):
		return
	var mi := SnowCarCap.new()
	mi.name = "Schnee"
	mi.mesh = SnowCaps._to_mesh(arrays, SnowCapMaterials.car())
	mi.visibility_range_end = far_m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.keep = 1.0
	mi._parked = true
	SnowShelter.skip(mi)
	(instance_from_id(cell_id) as Node3D).add_child(mi)
	SnowCapSwitch.add(mi)


## Stops following the car while the cap is hidden ([SnowCapSwitch]).
func rest(on: bool) -> void:
	_last = Vector3.INF
	set_process(not on and not _parked)


func _process(delta: float) -> void:
	var at := global_position
	var speed := 0.0 if _last == Vector3.INF else at.distance_to(_last) / maxf(delta, 0.001)
	_last = at
	var target := REST if speed > MOVING else 1.0
	var rate := 1.0 / (BLOW_S if target < keep else SETTLE_S)
	keep = move_toward(keep, target, rate * delta)
	# Settling moves far less than a step per frame: compare with the value on screen.
	if absf(keep - _shown) > STEP or (keep == target and _shown != keep):
		_shown = keep
		set_instance_shader_parameter(&"snow_keep", keep)
