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

var keep := REST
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


static func _merge_into(cell: Node3D, parts: Array, caps: Dictionary, far_m: float) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var any := false
	for p: Array in parts:
		var cap: ArrayMesh = caps.get((p[0] as Mesh).get_instance_id())
		if cap != null:
			st.append_from(cap, 0, p[1] as Transform3D)
			any = true
	if not any:
		return
	var mi := SnowCarCap.new()
	mi.name = "Schnee"
	mi.mesh = st.commit()
	mi.mesh.surface_set_material(0, SnowCapMaterials.car())
	mi.visibility_range_end = far_m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.keep = 1.0
	mi._parked = true
	SnowShelter.skip(mi)
	cell.add_child(mi)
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
	var k := move_toward(keep, target, rate * delta)
	if absf(k - keep) > 0.002:
		keep = k
		set_instance_shader_parameter(&"snow_keep", keep)
