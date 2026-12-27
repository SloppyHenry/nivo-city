class_name TrafficLights
extends Node3D
## Draws all vehicle and pedestrian lights of the city: the housings as a
## GLB MultiMesh (TrafficLightAssets) and the lamps as a glowing
## MultiMesh at the GLB lamp positions.
##
## On a phase change [method _on_phase_changed] only switches the lamps
## of the junctions near the camera; [method _process] catches up the pedestrian blinking
## and the near list. Unchanged energies aren't written.

## Glow shader for the lamps: instance color × energy from INSTANCE_CUSTOM.g.
const GLOW_SHADER: Shader = preload("res://assets/shaders/instanced_glow.gdshader")
## Edge length of a vehicle lamp.
const LAMP_SIZE: float = 0.3
## Number/order of the vehicle lamps: red, yellow, green (GLB offsets per index).
const LAMP_YS: Array[float] = [5.4, 4.95, 4.5]
## Edge length of a pedestrian lamp.
const PED_LAMP_SIZE: float = 0.26
## Heights of the pedestrian lamps: red, green.
const PED_LAMP_YS: Array[float] = [2.68, 2.32]
## Energy of a lit lamp.
const ON_ENERGY: float = 3.2
## Energy of a dark lamp.
const OFF_ENERGY: float = 0.07
## Longest time until the blinking lamps are updated, in seconds.
const BLINK_REFRESH: float = 0.05
const NEAR_DISTANCE: float = 260.0
const NEAR_REFRESH: float = 0.5
const GLOW_CYCLE: float = 0.0
## Lamps per vehicle light: red, yellow, green.
const LAMPS_PER_VEHICLE: int = 3
## Lamps per pedestrian light: red, green.
const LAMPS_PER_PED: int = 2
## Order of the vehicle signals for lamps 0 to 2.
const VEHICLE_LIGHTS: Array[TrafficPhaseModel.Light] = [
	TrafficPhaseModel.Light.RED,
	TrafficPhaseModel.Light.YELLOW,
	TrafficPhaseModel.Light.GREEN,
]
## Colors of the vehicle lamps, same index as [constant VEHICLE_LIGHTS].
const VEHICLE_COLORS: Array[Color] = [
	NeonPalette.SIGNAL_RED,
	NeonPalette.SIGNAL_YELLOW,
	NeonPalette.SIGNAL_GREEN,
]
## Colors of the pedestrian lamps: red, green.
const PED_COLORS: Array[Color] = [NeonPalette.SIGNAL_RED, NeonPalette.SIGNAL_GREEN]
## Cube size of the vehicle lamps.
const LAMP_CUBE := Vector3(LAMP_SIZE, LAMP_SIZE, LAMP_SIZE)
## Cube size of the pedestrian lamps.
const PED_LAMP_CUBE := Vector3(PED_LAMP_SIZE, PED_LAMP_SIZE, PED_LAMP_SIZE)
const UNIT_BOX := Vector3.ONE
const EMPTY_COLORS: Array[Color] = []

## Controller that provides the signals.
var _controller: TrafficLightController
## Lamp indices per junction; the phase change only sets these lamps.
var _group_lamps: Array[PackedInt32Array] = []
## Lamp MultiMesh: INSTANCE_CUSTOM.g is the energy per lamp.
var _lamps: MultiMesh
## Mirror of the lamp energies, same index as the lamp MultiMesh.
var _levels := PackedFloat32Array()
## Mirror of the lamp positions (headless doesn't read MultiMesh transforms).
var _lamp_positions: Array[Vector3] = []
## Time since the pedestrian lamps were last updated.
var _blink_time: float = 0.0
var _near: Dictionary = {}
var _near_time: float = 0.0


## Builds poles, arms, housings and lamps and connects the switching
## to the controller's [signal TrafficLightController.phase_changed].
func build(controller: TrafficLightController) -> void:
	for child: Node in get_children():
		child.queue_free()
	_controller = controller
	var layout: TrafficLayout = controller.layout
	var mesh := BoxMesh.new()
	mesh.size = UNIT_BOX
	var vehicle_housings: Array[Transform3D] = []
	var ped_housings: Array[Transform3D] = []
	var lamps: Array[Transform3D] = []
	var lamp_colors: Array[Color] = []
	for k: int in layout.vehicle_count():
		_vehicle_parts(layout, k, vehicle_housings, lamps, lamp_colors)
	for m: int in layout.ped_count():
		_ped_parts(layout, m, ped_housings, lamps, lamp_colors)
	# One batch per crossing: a whole quarter was drawn into the shadow of every street lamp.
	var spacing: float = _controller.layout.block_spacing / QuarterBatchNode.CELLS
	add_child(
		TrafficLightAssets.housing_quarters(
			"VehicleHousings", TrafficLightAssets.housing_mesh("vehicle"), vehicle_housings, spacing
		)
	)
	add_child(
		TrafficLightAssets.housing_quarters(
			"PedHousings", TrafficLightAssets.housing_mesh("ped"), ped_housings, spacing
		)
	)
	var lamp_inst := _instances("Lamps", mesh, lamps, lamp_colors, _lamp_material(), true)
	# The lit discs sit flush in their housings, which cast the shadow.
	lamp_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(lamp_inst)
	_lamps = lamp_inst.multimesh
	_levels.resize(lamps.size())
	_lamp_positions.clear()
	for t: Transform3D in lamps:
		_lamp_positions.append(t.origin)
	_group_lamps = layout.lamp_groups(LAMPS_PER_VEHICLE, LAMPS_PER_PED)
	controller.phase_changed.connect(_on_phase_changed)
	for g: int in _group_lamps.size():
		_refresh_group(g)


## GLB housing and three lamps of vehicle light [k]; the lamps sit at
## the part_transform offsets of the GLB's licht_* parts.
func _vehicle_parts(
	layout: TrafficLayout,
	k: int,
	housings: Array[Transform3D],
	lamps: Array[Transform3D],
	colors: Array[Color]
) -> void:
	var p: Vector3 = layout.vehicle_positions[k]
	var facing: Vector3 = -layout.vehicle_dirs[k]
	var placement := TrafficLightAssets.glb_placement(p, facing)
	housings.append(placement)
	var offsets := TrafficLightAssets.lamp_offsets("vehicle")
	for j: int in LAMP_YS.size():
		var c: Vector3 = placement * offsets[j]
		lamps.append(box(c, facing, LAMP_CUBE))
		colors.append(VEHICLE_COLORS[j])


## GLB housing and two lamps of pedestrian light [m] at the GLB offsets.
func _ped_parts(
	layout: TrafficLayout,
	m: int,
	housings: Array[Transform3D],
	lamps: Array[Transform3D],
	colors: Array[Color]
) -> void:
	var q: Vector3 = layout.ped_positions[m]
	var f: Vector3 = layout.ped_facings[m]
	var placement := TrafficLightAssets.glb_placement(q, f)
	housings.append(placement)
	var offsets := TrafficLightAssets.lamp_offsets("ped")
	for j: int in PED_LAMP_YS.size():
		var c: Vector3 = placement * offsets[j]
		lamps.append(box(c, f, PED_LAMP_CUBE))
		colors.append(PED_COLORS[j])


## Glow shader for the lamps: the energy comes per instance from INSTANCE_CUSTOM.g.
func _lamp_material() -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = GLOW_SHADER
	mat.set_shader_parameter(&"custom_level", true)
	mat.set_shader_parameter(&"cycle", GLOW_CYCLE)
	return mat


## Sets the lamps of junction [g] to the current signal.
func _refresh_group(g: int) -> void:
	for index: int in _group_lamps[g]:
		_set_level(index, _is_on(index))


## Lit state of lamp [index]: vehicle lamps by the signal,
## pedestrian lamps green on the lit signal and red only without blinking.
func _is_on(index: int) -> bool:
	var offset: int = _controller.layout.vehicle_count() * LAMPS_PER_VEHICLE
	if index < offset:
		var light: TrafficPhaseModel.Light = _controller.get_vehicle_signal(
			index / LAMPS_PER_VEHICLE
		)
		return light == VEHICLE_LIGHTS[index % LAMPS_PER_VEHICLE]
	var crossing: int = (index - offset) / LAMPS_PER_PED
	var walk: bool = _controller.ped_light_on(crossing)
	if index % LAMPS_PER_PED == 0:
		var dont_walk: bool = (
			_controller.ped_walk_state(crossing) == (TrafficPhaseModel.Walk.DONT_WALK)
		)
		return not walk and dont_walk
	return walk


## Updates the pedestrian lamps: only the values that actually change.
func _refresh_ped_lights() -> void:
	var offset: int = _controller.layout.vehicle_count() * LAMPS_PER_VEHICLE
	var peds: Array[int] = _controller.layout.ped_intersections
	for m: int in peds.size() * LAMPS_PER_PED:
		if not _near.is_empty() and not _near.has(peds[m / LAMPS_PER_PED]):
			continue
		_set_level(offset + m, _is_on(offset + m))


## Phase change of a junction: only switches the lamps of nearby junctions.
func _on_phase_changed(intersection: int) -> void:
	if not _near.is_empty() and not _near.has(intersection):
		return
	_refresh_group(intersection)


## Update the blinking pedestrian lamps at most every [constant BLINK_REFRESH]
## seconds; rebuild the near list every [constant NEAR_REFRESH] seconds;
## vehicle lamps only switch on a phase change.
func _process(delta: float) -> void:
	if _controller == null:
		return  # the light models follow later ([method CityLife.finish_step])
	_blink_time += delta
	_near_time += delta
	if _near_time >= NEAR_REFRESH:
		_near_time = 0.0
		var cam: Camera3D = null if get_viewport() == null else get_viewport().get_camera_3d()
		if cam != null:
			_near = _controller.layout.near_intersections(cam.global_position, NEAR_DISTANCE)
	if _blink_time >= BLINK_REFRESH:
		_blink_time = 0.0
		_refresh_ped_lights()


## Energy of lamp [index]: on or off, as the g value of the custom data.
## Unchanged energies are left alone: every write is expensive.
func _set_level(index: int, on: bool) -> void:
	var energy: float = ON_ENERGY if on else OFF_ENERGY
	if _levels[index] == energy:
		return
	_levels[index] = energy
	var c := Color.BLACK
	c.g = energy
	_lamps.set_instance_custom_data(index, c)


## Current energy of lamp [index] (mirror of the MultiMesh data, testable
## even without a real renderer).
func lamp_level(index: int) -> float:
	return _levels[index]


## Stored position of lamp [index] (mirror, testable without a renderer).
func lamp_position(index: int) -> Vector3:
	return _lamp_positions[index]


## A box instance: the local +Z axis points toward [facing], the
## axis lengths of the basis are the dimensions of [size].
static func box(center: Vector3, facing: Vector3, size: Vector3) -> Transform3D:
	var basis := Basis.looking_at(-facing, Vector3.UP).scaled_local(size)
	return Transform3D(basis, center)


## A MultiMesh of identical meshes: one instance per transform.
## [colors] empty = no instance colors, otherwise same index as [transforms].
func _instances(
	node_name: String,
	mesh: Mesh,
	transforms: Array[Transform3D],
	colors: Array[Color],
	material: Material,
	custom_data: bool
) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = not colors.is_empty()
	mm.use_custom_data = custom_data
	mm.mesh = mesh
	mm.instance_count = transforms.size()
	for i: int in transforms.size():
		mm.set_instance_transform(i, transforms[i])
		if mm.use_colors:
			mm.set_instance_color(i, colors[i])
	var inst := MultiMeshInstance3D.new()
	inst.name = node_name
	inst.multimesh = mm
	inst.material_override = material
	return inst
