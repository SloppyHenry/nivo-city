class_name PlayerCar
extends Node3D
## The drivable player car: Blender GLB scene (type of the taken-over car),
## driving physics and a camera behind the car or on the driver's seat. Wheels roll and
## steer, the steering wheel and speedometer follow, brake light and indicators switch.
##
## The driving physics live in [CarPhysics] (RefCounted). Only input,
## display and the camera that smoothly follows the car run here.

## Camera distance behind the car in m.
const CAM_BACK: float = 9.0
## Camera height above the ground in m.
const CAM_HEIGHT: float = 3.6
## Look-at point above the car in m.
const LOOK_HEIGHT: float = 1.2
## Look-at point in front of the car in m.
const LOOK_AHEAD: float = 4.0
## Camera follow speed.
const CAM_FOLLOW: float = 5.0
## Driver's eye relative to the steering wheel centre (car frame, +z front), and the
## fallback eye for models without a steering wheel.
const EYE_FROM_WHEEL := Vector3(0.0, 0.42, -0.42)
const EYE_FALLBACK := Vector3(0.38, 1.15, 0.0)
## Near plane in the driver's view (dashboard right in front) and behind the car.
const NEAR_INSIDE: float = 0.03
const NEAR_OUTSIDE: float = 0.05
## Look direction in the driver's view: slightly down, in front of the car.
const INSIDE_PITCH: float = -0.08
## Headlights: range, cone angle and energy.
const LIGHT_RANGE: float = 30.0
const LIGHT_ANGLE: float = 38.0
const LIGHT_ENERGY: float = 3.0
## Engine sound: base pitch and rise with speed, idle volume.
const ENGINE_PITCH_MIN: float = 0.6
const ENGINE_PITCH_GAIN: float = 2.2
const ENGINE_IDLE_DB: float = -22.0
## Position of the headlight on the car.
const LIGHT_POS := Vector3(0.0, 0.7, 1.9)
## Effect radius of the player car for plant touches.
const TOUCH_RADIUS: float = 1.2

## The car's driving physics.
## Build plan last shown ([method apply_plan]).
var shown_plan: Dictionary = {}
var physics: CarPhysics = CarPhysics.new()
## The camera (top level: follows the car itself).
var camera: Camera3D
## true = view from the seat ([member seat], else the driver's), false = camera behind the car.
var inside: bool = false
var seat := Vector3.INF
## Head turn of a passenger (yaw, pitch in rad): turns the seat view and the camera behind.
var look := Vector2.ZERO
## Camera position without obstacles (smoothed) and the free fraction of the way to it.
var _cam_free := Vector3.ZERO
var _cam_share: float = 1.0
## Engine sound (loop, pitch follows speed).
var engine: LoopPlayer
## Hupe.
var horn: AudioStreamPlayer
## Drawn roadway and terrain; without them everything is flat (y = 0).
var road: RoadHeight = null
## Obstacles: the city's building lots.
var lots: Array[Rect2] = []
## Real building footprints; when set they replace [member lots] for collision.
var walls: FootprintGrid = null
## Half the edge length of the map.
var half_extent: float = 100.0
## Centers of the other cars (xz) as obstacles for the player car.
var car_poses: Array[Vector3] = []
## Centers of the citizens and dogs (xz) as obstacles for the player car.
var ped_centers: Array[Vector2] = []
## The GLB scene and its moving parts.
var parts: PlayerCarModel = null
## Model data of the car type.
var model: VehicleModels.Model = null


## Gets the roadway from the city and registers the car with [PlantMotion].
func _ready() -> void:
	add_to_group(SnowTrails.CARS)
	var life := get_parent().get_node_or_null("CityLife") as CityLife
	if life != null:
		road = life.road
	var motion: Node = null
	if get_tree() != null:
		motion = get_tree().get_first_node_in_group("plant_motion")
	if motion != null and motion.has_method("register"):
		motion.call("register", self, TOUCH_RADIUS)


## Unregisters the car as a toucher.
func _exit_tree() -> void:
	var motion: Node = null
	if get_tree() != null:
		motion = get_tree().get_first_node_in_group("plant_motion")
	if motion != null and motion.has_method("unregister"):
		motion.call("unregister", self)


## Builds body, headlight and camera; [param color] is the car's neon color,
## [param typ] the car type ([VehicleModels]).
func setup(
	color: Color,
	p_lots: Array[Rect2],
	p_half_extent: float,
	typ: StringName = VehicleModels.PLAYER_TYPE
) -> void:
	lots = p_lots
	half_extent = p_half_extent
	parts = PlayerCarModel.new()
	parts.build(self, color, typ)
	model = parts.model
	var light := SpotLight3D.new()
	light.name = "Scheinwerfer"
	light.position = parts.light_pos(LIGHT_POS)
	light.spot_range = LIGHT_RANGE
	light.spot_angle = LIGHT_ANGLE
	light.light_energy = LIGHT_ENERGY
	light.light_color = NeonPalette.HEADLIGHT
	add_child(light)
	camera = Camera3D.new()
	camera.top_level = true
	camera.far = ViewRanges.camera_far(Settings.data.graphics.view_distance)
	camera.fov = float(Settings.data.graphics.fov)
	add_child(camera)
	engine = LoopPlayer.new()
	add_child(engine)
	engine.start_loop(SoundPaths.ENGINE, &"SFX", SoundPaths.ENGINE_DB)
	horn = AudioStreamPlayer.new()
	horn.stream = load(SoundPaths.HORN) as AudioStream
	horn.bus = &"SFX"
	add_child(horn)


## Builds plan [param plan] in: look, driving factors and headlight colour.
func apply_plan(plan: Dictionary) -> void:
	shown_plan = plan.duplicate(true)
	parts.show_plan(plan)
	physics.tune(TuningRules.values(plan))
	var head := str(plan.get("licht", ""))
	(get_node("Scheinwerfer") as SpotLight3D).light_color = (
		Color(head) if not head.is_empty() else NeonPalette.HEADLIGHT
	)


## Puts the car at a spot facing [yaw] (0 = +z).
func place(pos: Vector2, yaw: float) -> void:
	physics.place(pos, yaw)
	apply_pose(INF)
	_snap_camera()


## Parked: no input, no engine, no light; the car stays as an obstacle.
func park() -> void:
	physics.speed = 0.0
	set_physics_process(false)
	engine.stop()
	(get_node("Scheinwerfer") as SpotLight3D).visible = false
	camera.current = false


## Getting back in: controls, engine and light on, camera behind the car.
func unpark() -> void:
	set_physics_process(true)
	if engine.is_inside_tree():
		engine.play()
	(get_node("Scheinwerfer") as SpotLight3D).visible = true
	_snap_camera()
	camera.make_current()


func is_parked() -> bool:
	return not is_physics_processing()


## Reads the controls and drives.
func _physics_process(delta: float) -> void:
	var throttle: float = Input.get_axis("car_back", "car_forward")
	var steer: float = Input.get_axis("car_left", "car_right")
	var before := physics.speed
	drive(delta, throttle, steer, Input.is_action_pressed("car_brake"))
	PadRumble.car_step(before, physics.speed)
	follow_camera(delta)
	_update_sound()


## One driving step with given controls (also for tests).
func drive(delta: float, throttle: float, steer: float, brake: bool) -> void:
	var before := physics.speed
	physics.step(delta, throttle, steer, brake)
	if parts != null:
		parts.braking = PlayerCarModel.is_braking(brake, throttle, before)
		parts.steer_input = steer
		parts.animate(physics, delta)
	if walls != null:
		physics.collide_walls(walls, half_extent)
	else:
		physics.collide(lots, half_extent)
	physics.collide_cars(car_poses)
	physics.collide_pedestrians(ped_centers)
	apply_pose()


## Transfers the physics to the node transform and puts the car on the roadway or
## terrain. [param near]: reference height, normally the previous one (INF when placing).
func apply_pose(near: float = NAN) -> void:
	var from := position.y if is_nan(near) else near
	position = Vector3(physics.position.x, 0.0, physics.position.y)
	rotation = Vector3(0.0, physics.yaw, 0.0)
	if road == null:
		return
	var pose := CarPose.solve(road, physics.position, physics.yaw, from)
	position.y = pose.x
	rotation = Vector3(pose.y, physics.yaw, pose.z)


## Switches between driver's view ([param on]) and follow camera; the camera jumps at once.
func set_inside(on: bool) -> void:
	inside = on
	camera.near = NEAR_INSIDE if on else NEAR_OUTSIDE
	_snap_camera()


## Driver's eye in the car frame.
func eye_local() -> Vector3:
	if seat != Vector3.INF:
		return seat
	if model == null or model.lenkrad_m == Vector3.INF:
		return EYE_FALLBACK
	return model.lenkrad_m + EYE_FROM_WHEEL


## Puts the camera on the driver's seat, looking ahead with the car (pitch and roll too).
func _seat_camera() -> void:
	var xf := global_transform if is_inside_tree() else transform
	camera.transform = (
		xf
		* Transform3D(
			Basis(Vector3.UP, PI + look.x) * Basis(Vector3.RIGHT, INSIDE_PITCH + look.y),
			eye_local()
		)
	)


## The camera jumps behind the car (or onto the seat) immediately.
func _snap_camera() -> void:
	if inside:
		_seat_camera()
		return
	_cam_free = _cam_target()
	camera.position = _cam_free
	_cam_share = _free_share()
	camera.position = _cam_pivot().lerp(camera.position, _cam_share)
	_aim_camera()


## Smooth camera follow; in front of buildings the camera moves closer to the car
## at once and only drifts back slowly.
func follow_camera(delta: float) -> void:
	if inside:
		_seat_camera()
		return
	var t: float = 1.0 - exp(-CAM_FOLLOW * delta)
	_cam_free = _cam_free.lerp(_cam_target(), t)
	var share := _free_share()
	if share < _cam_share:
		_cam_share = share
	else:
		_cam_share = lerpf(_cam_share, share, 1.0 - exp(-OrbitCamera.GROW_RATE * 0.5 * delta))
	camera.position = _cam_pivot().lerp(_cam_free, _cam_share)
	_aim_camera()


## Point above the car from which the camera's line of sight is checked.
func _cam_pivot() -> Vector3:
	return position + Vector3(0.0, LOOK_HEIGHT + 0.6, 0.0)


## Free fraction of the way from the pivot to the unobstructed camera position.
func _free_share() -> float:
	var share := OrbitCamera.grid_share(walls, _cam_pivot(), _cam_free)
	if walls == null and not lots.is_empty():
		var from := Vector2(position.x, position.z)
		var to := Vector2(_cam_free.x, _cam_free.z)
		for lot: Rect2 in lots:
			share = minf(share, OrbitCamera.entry_share(from, to, lot.grow(OrbitCamera.WALL_GAP)))
	return maxf(share, 0.15)


## Target camera position behind the car (above the terrain height).
func _cam_target() -> Vector3:
	var f: Vector2 = physics.forward().rotated(-look.x)
	return Vector3(
		position.x - f.x * CAM_BACK, position.y + CAM_HEIGHT, position.z - f.y * CAM_BACK
	)


## Points the camera at a spot in front of the car.
func _aim_camera() -> void:
	var f: Vector2 = physics.forward().rotated(-look.x)
	var look := Vector3(
		position.x + f.x * LOOK_AHEAD, position.y + LOOK_HEIGHT, position.z + f.y * LOOK_AHEAD
	)
	camera.look_at(look, Vector3.UP)


## Engine sound by speed; horn on key press.
func _update_sound() -> void:
	var ratio: float = absf(physics.speed) / CarPhysics.MAX_SPEED
	engine.pitch_scale = ENGINE_PITCH_MIN + ENGINE_PITCH_GAIN * ratio
	engine.volume_db = lerpf(ENGINE_IDLE_DB, SoundPaths.ENGINE_DB, clampf(ratio * 2.0, 0.0, 1.0))
	if Input.is_action_just_pressed("car_horn"):
		horn.play()
