class_name VehicleLights
extends Node3D
## Ground light of all AI cars: low beam in front, red spot behind.
##
## The low beam is a light volume per car ([VehicleBeamVolumes]) that also
## lights kerbs, walls and trees; the red spot behind is one plane per car in
## a [MultiMeshInstance3D], brighter when braking. Both sit rigidly
## in the car frame, the lamps come from the model (`scheinwerfer_m`). The cars nearest
## the camera get real headlights ([constant SPOT_COUNTS] per light quality),
## blended as in [LightBudget].

const BEAM_SHADER: Shader = preload("res://assets/shaders/vehicle_beam.gdshader")

## Lamp positions when the model has none: half spacing and distance ahead.
const LAMP_HALF: float = 0.65
const LAMP_FRONT: float = 1.9
## Tail light spot: width, length, opacity.
const REAR_WIDTH: float = 2.8
const REAR_LENGTH: float = 2.4
const REAR_OPACITY: float = 0.12
## Tail light energy when decelerating and in normal operation.
const BRAKE_FACTOR: float = 1.8
const PLAIN_ENERGY: float = 1.0
## Distance from the car center to the front and rear edge (car 4 m long).
const HALF_CAR_LENGTH: float = 2.0
## Height of the light surfaces above the roadway.
const BEAM_Y: float = 0.05
## Real headlights: range, angle, energy, specular, height, and downward tilt (radians).
const SPOT_RANGE: float = 22.0
const SPOT_ANGLE: float = 36.0
const SPOT_ENERGY: float = 0.2
const SPOT_SPECULAR: float = 0.15
const SPOT_ATTENUATION: float = 0.8
const SPOT_HEIGHT: float = 0.7
const SPOT_PITCH: float = 0.07
## Number of real headlights per light_quality level (LOW … ULTRA).
const SPOT_COUNTS: Array[int] = [0, 2, 4, 6]
## Seconds until the new distribution and seconds per change blend.
const SPOT_UPDATE: float = 0.25
const SPOT_FADE: float = 0.3
## Axis of the headlight in its local frame (Godot 4: -Z).
const SHINE_AXIS := Vector3(0.0, 0.0, -1.0)
const HALF: float = 0.5

## The cars' city; [member traffic] provides the cars every frame.
var traffic: VehicleTraffic = null
## The tail light spots and the low beam volumes of all visible cars.
var _beams: MultiMeshInstance3D = null
var _volumes: VehicleBeamVolumes = null
## The real headlights; at most as many as the quality allows.
var _spots: Array[SpotLight3D] = []
## The car per headlight; null = none assigned.
var _assigned: Array = []
## Target car of the running fade-out; null = no car after the blend.
var _next: Array = []
## true = this headlight is currently fading out or in.
var _switching: Array[bool] = []
## Wait until the next distribution.
var _timer: float = SPOT_UPDATE


## The beam batch is created as a child, the headlights stay empty.
func setup(p_traffic: VehicleTraffic) -> void:
	traffic = p_traffic
	var beams := _build_beams()
	_beams = beams
	beams.layers = 1 << (CityMirror.MOVER_LAYER - 1)
	add_child(beams)
	_volumes = VehicleBeamVolumes.new()
	add_child(_volumes)
	_volumes.setup()
	CarLight.replaces(beams)
	CarLight.replaces(_volumes)
	var light := CarLight.new()
	add_child(light)
	light.setup(p_traffic)
	var wheels := VehicleWheels.new()
	wheels.name = "VehicleWheels"
	add_child(wheels)
	wheels.setup(p_traffic)
	_rebuild_spots()


## Headlight count for [quality]; for tests.
static func spot_budget_for(quality: int) -> int:
	return int(SPOT_COUNTS[clampi(quality, 0, SPOT_COUNTS.size() - 1)])


## The tail light spot in the car frame, behind the rear edge [param half_length].
static func rear_local(half_length: float = HALF_CAR_LENGTH) -> Transform3D:
	var basis := Basis.from_scale(Vector3(REAR_WIDTH, 1.0, REAR_LENGTH))
	return Transform3D(basis, Vector3(0.0, BEAM_Y, -(half_length + REAR_LENGTH * HALF)))


## The tail light energy, higher when decelerating.
static func rear_energy(braking: bool) -> float:
	return BRAKE_FACTOR if braking else PLAIN_ENERGY


## Instance data of a tail light spot: r = energy, b = opacity.
static func beam_data(energy: float, opacity: float) -> Color:
	return Color(energy, 0.0, opacity, 0.0)


## The two lamps of [param lamps] (car frame): half lateral spacing and how far
## ahead they sit; defaults if the model has none.
static func lamp_layout(lamps: Array[Vector3]) -> Vector2:
	if lamps.is_empty():
		return Vector2(LAMP_HALF, LAMP_FRONT)
	var lo: float = INF
	var hi: float = -INF
	var front: float = -INF
	for p: Vector3 in lamps:
		lo = minf(lo, p.x)
		hi = maxf(hi, p.x)
		front = maxf(front, p.z)
	var half: float = (hi - lo) * HALF
	return Vector2(half if half > 0.1 else LAMP_HALF, front)


## The real headlight in the car frame: between the lamps at [param local],
## shining forward and tilted slightly onto the road.
static func spot_local_transform(local := Vector3(0.0, SPOT_HEIGHT, LAMP_FRONT)) -> Transform3D:
	var basis := Basis(Vector3.UP, PI) * Basis(Vector3.RIGHT, -SPOT_PITCH)
	return Transform3D(basis, local)


## The headlight position in the car frame: middle of the model's lamps.
static func spot_local(car: Vehicle) -> Vector3:
	if car.model == null or car.model.scheinwerfer_m.is_empty():
		return Vector3(0.0, SPOT_HEIGHT, LAMP_FRONT)
	var sum := Vector3.ZERO
	for p: Vector3 in car.model.scheinwerfer_m:
		sum += p
	return sum / float(car.model.scheinwerfer_m.size())


## Lamps of [param car]: see [method lamp_layout].
static func car_lamps(car: Vehicle) -> Vector2:
	var none: Array[Vector3] = []
	return lamp_layout(none if car.model == null else car.model.scheinwerfer_m)


## The direction a headlight shines in the car frame; for tests.
static func spot_shine() -> Vector3:
	return spot_local_transform().basis * SHINE_AXIS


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
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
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
		light.spot_attenuation = SPOT_ATTENUATION
		light.light_energy = 0.0
		light.light_specular = SPOT_SPECULAR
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


## All visible cars.
func _visible_cars() -> Array[Vehicle]:
	var cars: Array[Vehicle] = []
	for car: Vehicle in traffic.vehicles:
		if car.visible:
			cars.append(car)
	return cars


## Beam volume and tail light spot per visible car, rigid in the car frame.
func _update_beams() -> void:
	if traffic.sim != null and not traffic.mirrored:
		return NativeTraffic.lights(traffic, _volumes, _beams)
	var cars: Array[Vehicle] = _visible_cars()
	_volumes.update(cars)
	var mm: MultiMesh = _beams.multimesh
	var to_local: Transform3D = _beams.global_transform.affine_inverse()
	mm.instance_count = cars.size()
	for i: int in cars.size():
		var car := cars[i]
		var rear := rear_local(car.half_length())
		var th := car.tail_heading()
		var tail := Transform3D(Basis(Vector3.UP, atan2(th.x, th.y)), car.tail_origin())
		mm.set_instance_transform(i, to_local * tail * rear)
		mm.set_instance_color(i, NeonPalette.TAILLIGHT)
		mm.set_instance_custom_data(i, beam_data(rear_energy(car.driver.braking), REAR_OPACITY))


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
	_update_beams()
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
	var live: bool = car != null and car.visible and not CarLight.enabled
	if car != null and not car.visible and not _switching[i]:
		_switching[i] = true
		_next[i] = null
	spot.visible = live
	if live:
		spot.global_transform = car.global_transform * spot_local_transform(spot_local(car))
