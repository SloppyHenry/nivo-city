class_name PlayerCar
extends Node3D
## The drivable player car: Blender GLB scene (type of the taken-over car),
## driving physics and a camera behind the car or on the driver's seat. Wheels roll and
## steer, the steering wheel and speedometer follow, brake light and indicators switch.
##
## The driving physics live in [CarPhysics] (RefCounted). Only input,
## display and the camera that smoothly follows the car run here.

## Driver's eye relative to the steering wheel centre (car frame, +z front), and the
## fallback eye for models without a steering wheel.
## Lowered for better view.
const EYE_FROM_WHEEL := Vector3(0.0, 0.35, -0.42)
const EYE_FALLBACK := Vector3(0.38, 1.05, 0.0)
## Near plane in the driver's view (dashboard right in front) and behind the car.
const NEAR_INSIDE: float = 0.03
const NEAR_OUTSIDE: float = 0.05
## Headlights: range, cone angle, energy and specular (soft enough not to blow out snow/cars).
const LIGHT_RANGE: float = 26.0
const LIGHT_ANGLE: float = 36.0
const LIGHT_ENERGY: float = 1.0
const LIGHT_SPECULAR: float = 0.15
const LIGHT_ATTENUATION: float = 0.8
## Position of the headlight on the car; the front is +z, a spot light shines along -z.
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
## Follow and seat camera logic.
var _cam := PlayerCarCamera.new(self)
## Car sound ([CarSound]) and its player (kept as [member engine] for park/unpark).
var sound: CarSound
var engine: AudioStreamPlayer
## Mouse and Q/E looking around ([CarHead]).
var head := CarHead.new()
## The last step was driven here ([method drive]): the body pose comes from the physics.
var _driven: bool = false
## Top speed of the type (m/s), for the engine revs.
var _top: float = CarPhysics.MAX_SPEED
## Hupe.
var horn: AudioStreamPlayer
## Drawn roadway and terrain; without them everything is flat (y = 0).
var road: RoadHeight = null
## Obstacles: the city's building lots.
var lots: Array[Rect2] = []
## Real building footprints; when set they replace [member lots] for collision.
var walls: FootprintGrid = null
## Lamps, trunks, furniture, railings … the car runs into; null without the Rust library.
var solids: SolidWorld = null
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
## Shallows, flooded engine and sinking ([CarWater]).
var water: CarWater = null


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
	physics.use_type(model.typ, VehicleBuild.size(model))
	_top = float(VehicleBuild.spec(model.typ).get("top", CarPhysics.MAX_SPEED))
	var light := SpotLight3D.new()
	light.name = "Scheinwerfer"
	light.transform = VehicleLights.spot_local_transform(parts.light_pos(LIGHT_POS))
	light.spot_range = LIGHT_RANGE
	light.spot_angle = LIGHT_ANGLE
	light.spot_attenuation = LIGHT_ATTENUATION
	light.light_energy = LIGHT_ENERGY
	light.light_specular = LIGHT_SPECULAR
	light.light_color = NeonPalette.HEADLIGHT
	add_child(light)
	camera = Camera3D.new()
	camera.top_level = true
	add_child(camera)
	_apply_view_options(&"graphics")
	Settings.changed.connect(_apply_view_options)
	water = CarWater.attach(self)
	sound = CarSound.new()
	sound.name = "Klang"
	add_child(sound)
	sound.start(model.typ)
	engine = sound.player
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
func place(pos: Vector2, yaw: float, near: float = INF) -> void:
	physics.place(pos, yaw)
	apply_pose(near)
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
## View distance and field of view, also when they change during the ride.
func _apply_view_options(section: StringName) -> void:
	if section == &"graphics":
		camera.far = ViewRanges.camera_far(Settings.data.graphics.view_distance)
		camera.fov = float(Settings.data.graphics.fov)


func _physics_process(delta: float) -> void:
	var throttle: float = Input.get_axis("car_back", "car_forward")
	var steer: float = Input.get_axis("car_left", "car_right")
	head.step(delta, Input.get_axis("camera_orbit_right", "camera_orbit_left"), inside)
	look = head.look
	var before := physics.speed
	drive(delta, throttle, steer, Input.is_action_pressed("car_brake"))
	PadRumble.car_step(before, physics.speed)
	follow_camera(delta)
	_update_sound(throttle)


## The mouse turns the view while driving; it swings back once the mouse rests.
func _unhandled_input(event: InputEvent) -> void:
	var motion := event as InputEventMouseMotion
	if motion == null or is_parked() or Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		return
	head.mouse(motion.screen_relative * AvatarController.MOUSE_SPEED, inside)


## One driving step with given controls (also for tests).
func drive(delta: float, throttle: float, steer: float, brake: bool) -> void:
	if water != null and water.engine_dead():
		throttle = 0.0
		steer = 0.0
	var before := physics.speed
	physics.ground = VehicleBuild.ground(road, model, physics.position, physics.yaw, position.y)
	physics.step(delta, throttle, steer, brake)
	_driven = physics.native != null
	if parts != null:
		parts.braking = PlayerCarModel.is_braking(brake, throttle, before)
		parts.steer_input = steer
		parts.animate(physics, delta)
	if walls != null:
		physics.collide_walls(walls, half_extent)
	else:
		physics.collide(lots, half_extent)
	if solids != null:
		physics.collide_solids(solids, position.y)
	physics.collide_cars(car_poses)
	physics.collide_pedestrians(ped_centers)
	apply_pose()
	if water != null:
		water.after_drive(delta)


## Half width and half length of the car (m).
func half_size() -> Vector2:
	var who := physics.hitter()
	return Vector2(who.y, who.z)


## Transfers the physics to the node transform and puts the car on the roadway or
## terrain. [param near]: reference height, normally the previous one (INF when placing).
func apply_pose(near: float = NAN) -> void:
	var from := position.y if is_nan(near) else near
	position = Vector3(physics.position.x, 0.0, physics.position.y)
	rotation = Vector3(0.0, physics.yaw, 0.0)
	if _driven:
		var body := physics.body_pose()
		position.y = body.x
		rotation = Vector3(body.y, physics.yaw, body.z)
		_driven = false
		return
	if road == null:
		return
	var pose := CarPose.solve(road, physics.position, physics.yaw, from)
	position.y = pose.x
	rotation = Vector3(pose.y, physics.yaw, pose.z)


## Switches between driver's view ([param on]) and follow camera; the camera jumps at once.
func set_inside(on: bool) -> void:
	inside = on
	head.reset()
	look = head.look
	camera.near = NEAR_INSIDE if on else NEAR_OUTSIDE
	_snap_camera()


## Driver's eye in the car frame.
func eye_local() -> Vector3:
	if seat != Vector3.INF:
		return seat
	var spec := VehicleBuild.spec(model.typ) if model != null else {}
	var own := VehicleBuild.eye(
		parts.scene if parts != null else null, spec.get("eye", Vector3.ZERO)
	)
	if own != Vector3.INF:
		return own
	if model == null or model.lenkrad_m == Vector3.INF:
		return EYE_FALLBACK
	return model.lenkrad_m + EYE_FROM_WHEEL


## The camera jumps behind the car (or onto the seat) immediately.
func _snap_camera() -> void:
	_cam.snap()


## Smooth camera follow ([PlayerCarCamera]).
func follow_camera(delta: float) -> void:
	_cam.follow(delta)


## Engine, tyres and brakes by what the car does; horn on key press.
func _update_sound(throttle: float) -> void:
	var feel := physics.feel()
	var top := minf(physics.limit, _top)
	var braking := feel[2] > 0.5 if feel.size() > 2 else false
	sound.drive(physics.speed, top, throttle, braking, feel)
	if Input.is_action_just_pressed("car_horn"):
		horn.play()
