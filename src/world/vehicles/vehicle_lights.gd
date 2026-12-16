class_name VehicleLights
extends Node3D
## Ground light of all AI cars: light cone in front, red spot behind.
##
## One [MultiMeshInstance3D], two instances per car: an additive cone in front
## (2 → 5 m wide, 12 m, bent and shortened in curves by [BeamCurve]) and a red
## spot behind, 2.5 times brighter when braking. The cars nearest the camera
## get real headlights ([constant SPOT_COUNTS] per light quality), blended as in [LightBudget].

const BEAM_SHADER: Shader = preload("res://assets/shaders/vehicle_beam.gdshader")

## Light cone: width at the back and front, length, opacity in m or 0..1.
const CONE_NEAR_WIDTH: float = 2.0
const CONE_FAR_WIDTH: float = 5.0
const CONE_LENGTH: float = 12.0
const CONE_OPACITY: float = 0.75
## Tail light spot: width, length, opacity.
const REAR_WIDTH: float = 2.0
const REAR_LENGTH: float = 1.5
const REAR_OPACITY: float = 0.4
## Tail light energy when decelerating and in normal operation.
const BRAKE_FACTOR: float = 2.5
const PLAIN_ENERGY: float = 1.0
## Distance from the car center to the front and rear edge (car 4 m long).
const HALF_CAR_LENGTH: float = 2.0
## Height of the light surfaces above the roadway.
const BEAM_Y: float = 0.03
## Headlights as in the player car: range, angle, energy, height, distance.
const SPOT_RANGE: float = 30.0
const SPOT_ANGLE: float = 38.0
const SPOT_ENERGY: float = 3.0
const SPOT_HEIGHT: float = 0.7
const SPOT_OFFSET: float = 1.9
## Number of real headlights per light_quality level (LOW … ULTRA).
const SPOT_COUNTS: Array[int] = [0, 2, 4, 6]
## Seconds until the new distribution and seconds per change blend.
const SPOT_UPDATE: float = 0.25
const SPOT_FADE: float = 0.3
## Axis of the headlight in its local frame (Godot 4: -Z).
const SHINE_AXIS := Vector3(0.0, 0.0, -1.0)
## Rotation around y that brings [constant SHINE_AXIS] onto the driving direction.
const SPOT_SPIN: float = PI
const HALF: float = 0.5
const UP := Vector3(0.0, 1.0, 0.0)
const MODE_CONE: float = 0.0  # mode of the instance data: 0 = cone, 1 = spot
const MODE_DOT: float = 1.0

## The cars' city; [member traffic] provides the cars every frame.
var traffic: VehicleTraffic = null
## The cone and spot batch over all visible cars.
var _beams: MultiMeshInstance3D = null
## The real headlights; at most as many as the quality allows.
var _spots: Array[SpotLight3D] = []
## Das Auto je Scheinwerfer; null = keiner zugewiesen.
var _assigned: Array = []
## Target car of the running fade-out; null = no car after the blend.
var _next: Array = []
## true = this headlight is currently fading out or in.
var _switching: Array[bool] = []
## Wait until the next distribution.
var _timer: float = SPOT_UPDATE
## Curvature per car: bends and shortens cone and headlight in curves.
var _curve := BeamCurve.new()


## The cone batch is created as a child, the headlights stay empty.
func setup(p_traffic: VehicleTraffic) -> void:
	traffic = p_traffic
	var beams := _build_beams()
	_beams = beams
	add_child(beams)
	var wheels := VehicleWheels.new()
	wheels.name = "VehicleWheels"
	add_child(wheels)
	wheels.setup(p_traffic)
	_rebuild_spots()


## Headlight count for [quality]; for tests.
static func spot_budget_for(quality: int) -> int:
	return int(SPOT_COUNTS[clampi(quality, 0, SPOT_COUNTS.size() - 1)])


## The cone at [pos] toward [heading]: starts at the car front, points along
## [aim] (default straight ahead) and is [length] long (default 12 m).
static func cone_transform(
	pos: Vector3,
	heading: Vector2,
	half_length: float = HALF_CAR_LENGTH,
	aim := Vector2.ZERO,
	length: float = CONE_LENGTH
) -> Transform3D:
	var dir: Vector2 = heading if aim == Vector2.ZERO else aim
	var basis := Basis(Vector3.UP, atan2(dir.x, dir.y)).scaled(Vector3(CONE_FAR_WIDTH, 1.0, length))
	var front := pos + Vector3(heading.x, 0.0, heading.y) * half_length
	return Transform3D(basis, front + Vector3(dir.x, 0.0, dir.y) * length * HALF + UP * BEAM_Y)


## The tail light spot behind the car at [pos] toward [heading].
static func rear_transform(
	pos: Vector3, heading: Vector2, half_length: float = HALF_CAR_LENGTH
) -> Transform3D:
	var yaw: float = atan2(heading.x, heading.y)
	var basis := Basis(Vector3.UP, yaw).scaled(Vector3(REAR_WIDTH, 1.0, REAR_LENGTH))
	var forward := Vector3(heading.x, 0.0, heading.y)
	var center := pos - forward * (half_length + REAR_LENGTH * HALF) + UP * BEAM_Y
	return Transform3D(basis, center)


## The tail light energy: 2.5 times when decelerating.
static func rear_energy(braking: bool) -> float:
	return BRAKE_FACTOR if braking else PLAIN_ENERGY


## Instance data of a light surface: r = energy, g = mode, b = opacity.
static func beam_data(energy: float, mode: float, opacity: float) -> Color:
	return Color(energy, mode, opacity, 0.0)


## A car's headlight: at the front in roadway direction, low as in the player car.
static func spot_transform(
	pos: Vector3, heading: Vector2, local := Vector3(0.0, SPOT_HEIGHT, SPOT_OFFSET)
) -> Transform3D:
	var yaw: float = atan2(heading.x, heading.y)
	var basis := Basis(Vector3.UP, yaw + SPOT_SPIN)
	var center := pos + Basis(Vector3.UP, yaw) * local
	return Transform3D(basis, center)


## The headlight in the car frame: middle of the model's `scheinwerfer_m`.
static func spot_local(car: Vehicle) -> Vector3:
	if car.model == null or car.model.scheinwerfer_m.is_empty():
		return Vector3(0.0, SPOT_HEIGHT, SPOT_OFFSET)
	var sum := Vector3.ZERO
	for p: Vector3 in car.model.scheinwerfer_m:
		sum += p
	return sum / float(car.model.scheinwerfer_m.size())


## The direction a headlight shines from; for tests and image tracking.
static func spot_shine(heading: Vector2) -> Vector3:
	return spot_transform(Vector3.ZERO, heading).basis * SHINE_AXIS


## The level as a MultiMesh batch with colors and instance data.
func _build_beams() -> MultiMeshInstance3D:
	var node := MultiMeshInstance3D.new()
	node.name = "Beams"
	var mesh := PlaneMesh.new()
	mesh.size = Vector2.ONE
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = true
	mm.mesh = mesh
	node.multimesh = mm
	var mat := ShaderMaterial.new()
	mat.shader = BEAM_SHADER
	node.material_override = mat
	# No visibility range on the collecting node: it would apply from its center, not per car.
	return node


## With a new light quality the headlight count has to be rebuilt.
func _ready() -> void:
	Settings.changed.connect(_on_settings_changed)


## With a new quality [func _rebuild_spots] rebuilds the pool.
func _on_settings_changed(section: StringName) -> void:
	if section == &"graphics":
		_rebuild_spots()


## Bring the headlights to the quality's count: add new ones, remove the last ones.
func _rebuild_spots() -> void:
	var wanted: int = spot_budget_for(Settings.data.graphics.light_quality)
	while _spots.size() < wanted:
		var light := SpotLight3D.new()
		light.spot_range = SPOT_RANGE
		light.spot_angle = SPOT_ANGLE
		light.light_energy = 0.0
		light.light_color = NeonPalette.HEADLIGHT
		light.shadow_enabled = false
		add_child(light)
		_spots.append(light)
	while _spots.size() > wanted:
		_spots.pop_back().queue_free()
	_resize_pool()


## The helper lists follow the headlight pool.
func _resize_pool() -> void:
	_assigned.resize(_spots.size())
	_next.resize(_spots.size())
	_switching.resize(_spots.size())


## Alle sichtbaren Autos.
func _visible_cars() -> Array[Vehicle]:
	var cars: Array[Vehicle] = []
	for car: Vehicle in traffic.vehicles:
		if car.visible:
			cars.append(car)
	return cars


## Cone and spot per visible car; two instances per car, rebuilt every frame.
func _update_beams(delta: float) -> void:
	var cars: Array[Vehicle] = _visible_cars()
	_curve.prune(traffic.vehicles)
	var mm: MultiMesh = _beams.multimesh
	mm.instance_count = 2 * cars.size()
	for i: int in cars.size():
		var car := cars[i]
		var heading := car.driver.display_heading()
		var pos := car.global_position
		var half := car.half_length()
		var k := _curve.update(car, heading, Vector2(pos.x, pos.z), delta)
		var length := CONE_LENGTH * BeamCurve.share(k)
		var aim := BeamCurve.aim(heading, k, length)
		mm.set_instance_transform(2 * i, cone_transform(pos, heading, half, aim, length))
		var tail := rear_transform(car.tail_origin(), car.tail_heading(), half)
		mm.set_instance_transform(2 * i + 1, tail)
		mm.set_instance_color(2 * i, NeonPalette.HEADLIGHT)
		mm.set_instance_color(2 * i + 1, NeonPalette.TAILLIGHT)
		mm.set_instance_custom_data(2 * i, beam_data(PLAIN_ENERGY, MODE_CONE, CONE_OPACITY))
		mm.set_instance_custom_data(
			2 * i + 1, beam_data(rear_energy(car.driver.braking), MODE_DOT, REAR_OPACITY)
		)


## Redistributes the headlights to the visible cars closest to the camera.
func _refresh_spots() -> void:
	if _spots.is_empty():
		return
	var vp: Viewport = get_viewport()
	if vp == null:
		return
	var cam: Camera3D = vp.get_camera_3d()
	if cam == null:
		return
	var cars := _visible_cars()
	var points: Array[Vector3] = []
	for car: Vehicle in cars:
		points.append(car.global_position)
	var picked := LightBudget.nearest(points, cam.global_position, _spots.size())
	for k: int in _spots.size():
		var target: Vehicle = null if k >= picked.size() else cars[picked[k]]
		if _switching[k] or _assigned[k] == target:
			continue
		if _assigned[k] == null:
			_assigned[k] = target
		else:
			_switching[k] = true
			_next[k] = target


## Fades running changes and sets the headlight pose every frame.
func _process(delta: float) -> void:
	_update_beams(delta)
	_timer -= delta
	if _timer <= 0.0:
		_timer = SPOT_UPDATE
		_refresh_spots()
	for i: int in _spots.size():
		_fade_spot(_spots[i], i, delta)


## [param entry] as a car; null if empty or the car was already removed. A removed
## car must not go into a typed variable.
static func _alive(entry: Variant) -> Vehicle:
	return entry if is_instance_valid(entry) else null


## Blend of this headlight: down on a change, up with an assigned car.
func _fade_spot(spot: SpotLight3D, i: int, delta: float) -> void:
	var step: float = SPOT_ENERGY * delta / SPOT_FADE
	if _switching[i]:
		spot.light_energy = maxf(spot.light_energy - step, 0.0)
		if spot.light_energy <= 0.0:
			_assigned[i] = _alive(_next[i])
			_next[i] = null
			_switching[i] = false
	elif _assigned[i] != null and spot.light_energy < SPOT_ENERGY:
		spot.light_energy = minf(spot.light_energy + step, SPOT_ENERGY)
	var car := _alive(_assigned[i])
	if car == null:
		_assigned[i] = null
	var live: bool = car != null and car.visible
	if car != null and not live and not _switching[i]:
		_switching[i] = true
		_next[i] = null
	spot.visible = live
	if live:
		var k := _curve.current(car)
		var h := car.driver.display_heading()
		spot.spot_range = SPOT_RANGE * BeamCurve.share(k)
		var t := spot_transform(car.global_position, h, spot_local(car))
		t.basis = spot_transform(Vector3.ZERO, BeamCurve.aim(h, k, CONE_LENGTH)).basis
		spot.transform = t
