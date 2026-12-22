class_name VehicleWheels
extends Node3D
## Wheels of all AI cars: one MultiMesh per car type, so every wheel can roll
## (draw calls: one batch per type, not per car). Only cars closer to the camera
## than their type's far-LOD distance get wheels; the far mesh has its own.

## The cars' city; [member traffic] provides the cars every frame.
var traffic: VehicleTraffic = null
## Floats per instance in the MultiMesh buffer (3×4 transform).
const FLOATS: int = 12
const PLAIN_SHADER: Shader = preload("res://assets/shaders/vehicle_plain.gdshader")

static var _plain: Dictionary[bool, ShaderMaterial] = {}

## Type -> MultiMeshInstance3D.
var _batches: Dictionary = {}


func setup(p_traffic: VehicleTraffic) -> void:
	traffic = p_traffic


## Transform of wheel [param i] of [param car] in the car frame, rolled by [param spin];
## front wheels (+z) are turned by [param steer] (yaw sign).
static func wheel_transform(
	model: VehicleModels.Model, i: int, spin: float, steer: float = 0.0, bend: float = 0.0
) -> Transform3D:
	# Wheel mesh is in GLB orientation (axle on x, front −Z): turn it into the car
	# frame; the right side is turned once more so the hub faces outwards.
	var turn := PI if not model.rad_rechts[i] else 0.0
	var yaw := steer if model.rad_pos[i].z > 0.0 else 0.0
	var basis := Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, spin) * Basis(Vector3.UP, turn)
	var t := Transform3D(basis, model.rad_pos[i])
	return BusModels.bent(t, model.gelenk, bend) if model.rad_hinten[i] else t


func _process(_delta: float) -> void:
	if traffic == null:
		return
	var cam: Camera3D = get_viewport().get_camera_3d() if get_viewport() != null else null
	var eye: Vector3 = cam.global_position if cam != null else Vector3.INF
	var bufs: Dictionary = {}
	for car: Vehicle in traffic.vehicles:
		var m := car.model
		if m == null or not car.visible:
			continue
		var at := car.global_position
		if eye.x != INF and eye.distance_squared_to(at) > m.far_from_m * m.far_from_m:
			continue
		var buf: PackedFloat32Array = bufs.get(car.typ, PackedFloat32Array())
		var xf := car.wheel_frame()
		for i: int in m.rad_pos.size():
			_append(buf, xf * wheel_transform(m, i, car.wheel_spin, car.steer_angle, car.bend))
		bufs[car.typ] = buf
	for typ: StringName in _batches:
		if not bufs.has(typ):
			(_batches[typ] as MultiMeshInstance3D).multimesh.visible_instance_count = 0
	for typ: StringName in bufs:
		_upload(_batch(typ).multimesh, bufs[typ])


## Twelve floats per instance (3×4 rows) as the MultiMesh buffer expects.
static func _append(buf: PackedFloat32Array, t: Transform3D) -> void:
	var b := t.basis
	(
		buf
		. append_array(
			[
				b.x.x,
				b.y.x,
				b.z.x,
				t.origin.x,
				b.x.y,
				b.y.y,
				b.z.y,
				t.origin.y,
				b.x.z,
				b.y.z,
				b.z.z,
				t.origin.z,
			]
		)
	)


## One buffer upload; capacity only grows, the rest is hidden.
static func _upload(mm: MultiMesh, buf: PackedFloat32Array) -> void:
	var n := buf.size() / FLOATS
	if mm.instance_count < n:
		mm.instance_count = maxi(n, mm.instance_count * 2)
	if buf.size() < mm.instance_count * FLOATS:
		buf.resize(mm.instance_count * FLOATS)
	mm.buffer = buf
	mm.visible_instance_count = n


## The batch of [param typ]; created on first use.
func _batch(typ: StringName) -> MultiMeshInstance3D:
	if _batches.has(typ):
		return _batches[typ]
	var node := MultiMeshInstance3D.new()
	node.name = "Raeder_%s" % typ
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = plain_mesh(VehicleModels.model(typ).wheel)
	node.multimesh = mm
	node.top_level = true
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	SnowShelter.skip(node)
	add_child(node)
	_batches[typ] = node
	return node


## Material without values per instance (paint, damage, dents), [param glow] for lit parts.
static func plain(glow: bool) -> ShaderMaterial:
	if not _plain.has(glow):
		var mat := ShaderMaterial.new()
		mat.shader = PLAIN_SHADER
		mat.set_shader_parameter(&"leuchtend", glow)
		_plain[glow] = mat
	return _plain[glow]


## Copy of [param mesh] (body materials of [VehicleModels]) with the plain material.
static func plain_mesh(mesh: ArrayMesh) -> ArrayMesh:
	var out := mesh.duplicate() as ArrayMesh
	for s: int in out.get_surface_count():
		out.surface_set_material(
			s, plain(mesh.surface_get_material(s) == VehicleModels.material(true))
		)
	return out
