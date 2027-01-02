class_name RemotePlayer
extends Node3D
## Another player's figure with a name tag: their [Avatar] on foot, a car in the car.
## Every machine computes height and tilt from its own map ([CarPose]).

## Height of the name tag above the ground in m.
## Above the tallest head (1.15 × afro up to 1.94 m ≈ 2.23 m).
const TAG_HEIGHT := 2.45
## Slowing down by more than this (m/s²) shows their brake light.
const BRAKING := 2.0

var buffer := PoseBuffer.new()
## Swimming and diving as the server reports it (or as the water here suggests).
var water := RemoteSwim.new()
var hop := RemoteHop.new()
## Their car falling into the water and sinking.
var sinking := RemotePlunge.new()
var body: Avatar
var tag := Label3D.new()
## Like [enum PlayerModeSwitch.Mode]; comes with `mitspieler`.
var mode: int = PlayerModeSwitch.Mode.FUSS
## Only built on the first time getting in.
var car: Node3D
## The Blender GLB car (same scene as the own [PlayerCar]).
var car_model: PlayerCarModel
## Their phone while out; {} = put away.
var phone: Dictionary = {}
## Their place ([ServerPlace]); {} outdoors.
var place: Dictionary = {}

## Id of the player.
var id := ""

var _profile: Dictionary = {}
var _color: Color
var _lamps: CarLightSource
var _speed := 0.0
## Last place below the ground, in the car or in the world.
var _below := Vector3.ZERO
## The car taken over from the traffic they drive ([TakenCar]); {} = their own.
var taken: Dictionary = {}
## Whether [member car] is built as a taxi, and as which car taken over.
var _taxi := false
var _built: Dictionary = {}
## Build plan of this player's car ([TuningRules]); shown while driving.
var car_plan: Dictionary = {}
var _shown_plan: Dictionary = {}


## Without [param profile], [param player_id] decides the look so everyone sees the same.
func setup(player_id: String, display_name: String, profile: Dictionary = {}) -> void:
	id = player_id
	var rng := RandomNumberGenerator.new()
	rng.seed = player_id.hash()
	_color = VehicleParts.random_color(rng)
	body = Avatar.new()
	body.add_to_group(CarLight.FIGURES)
	add_child(body)
	show_profile(profile if not profile.is_empty() else AvatarProfile.fallback(player_id))
	tag.text = display_name
	tag.position.y = TAG_HEIGHT
	tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	tag.font = UiFonts.mono()
	tag.font_size = 32
	tag.pixel_size = 0.012
	tag.outline_size = 10
	tag.modulate = NeonPalette.NEON_CYAN
	tag.outline_modulate = NeonPalette.NIGHT_SKY
	tag.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	add_child(tag)
	visible = false


## Dresses the figure according to [param profile].
func show_profile(profile: Dictionary) -> void:
	if profile == _profile:
		return
	var had := _profile.has("teile") or _profile.has("seed")
	_profile = profile.duplicate(true)
	body.apply(AvatarProfile.config(profile))
	HouseOccluder.never_hide(body)
	# Music on foot ([MusicDesk]): animated only for a figure already in view.
	body.headphones.wear(int(profile.get("kopfhoerer", 0)) == 1, had and visible)


## Takes over the report [param entry] ([method RemotePlayers.clean]) at [param time]. In a train
## the place in the car is smoothed, not the one in the world.
func report(time: float, entry: Dictionary, metro: MetroWorld) -> void:
	var now: Dictionary = entry["place"]
	var pos: Vector2 = entry["pos"]
	var yaw: float = entry["yaw"]
	if metro != null and MetroPlace.is_train(now):
		var p := MetroPlace.spot(now)
		pos = Vector2(p.x, p.z)
		yaw -= metro.yaw_at(now)
	var cars := MetroPlace.cars_between(place, now)
	if cars != 0:  # walked through the bellows
		buffer.shift(Vector2(0.0, cars * MetroRules.CAR))
		_below.z += cars * MetroRules.CAR
	elif _frame_of(now) != _frame_of(place):
		buffer = PoseBuffer.new()
	if MetroPlace.is_train(place) and not MetroPlace.is_train(now):
		MetroUse.show_seated(body, false)
	place = now
	buffer.add(time, pos, yaw)


## Below the ground: on the stairs, the platform or in the moving car.
func advance_below(time: float, delta: float, metro: MetroWorld) -> void:
	var pose := buffer.sample(time)
	if pose.is_empty():
		return
	_show_car(false)
	body.phone.show_phone(phone)
	var at: Vector2 = pose["pos"]
	var y := MetroPlace.spot(place).y
	if visible and absf(_below.y - y) < 1.0:
		y = lerpf(_below.y, y, 1.0 - exp(-12.0 * delta))
	var moved := Vector2(_below.x, _below.z).distance_to(at) if visible else 0.0
	_below = Vector3(at.x, y, at.y)
	var world := metro.pose_of(place, at, y, pose["yaw"])
	position = world["at"]
	rotation = Vector3(0.0, world["yaw"], 0.0)
	visible = true
	MetroUse.show_seated(body, metro.is_seated(place, id))
	hop.show_on(body, delta, true)
	body.motion.move(moved / delta if delta > 0.0 and moved > 0.001 and moved < 1.0 else 0.0)


## Reports with the same frame can be smoothed into each other.
static func _frame_of(p: Dictionary) -> String:
	return str(p["gebaeude"], p["stock"]) if MetroPlace.is_train(p) else ""


## Places the figure at the smoothed position for time [param time]; [param road] gives the car height
## and tilt.
## [param ground]: ground height on foot (indoors the floor, see [member RemotePlayers.ground_y]).
func advance(time: float, delta: float, road: RoadHeight = null, ground := 0.0) -> void:
	var pose := buffer.follow(time)
	if pose.is_empty():
		return
	var boating := mode == PlayerModeSwitch.Mode.BOOT
	var driving := mode in [PlayerModeSwitch.Mode.AUTO, PlayerModeSwitch.Mode.TAXI]
	# After getting in or appearing there is no reference height: topmost surface.
	var near := position.y if visible and car != null and car.visible else INF
	if driving and not is_nan(water.reported_y):
		near = water.reported_y  # the level of a car park
	if not driving and sinking.plunge != null:
		sinking.leave(self)
	_show_car(driving)
	body.phone.show_phone({} if driving else phone)
	if car != null:
		PhoneProp.mount(car, phone if driving else {})
	var at: Vector2 = pose["pos"]
	var yaw := float(pose["yaw"])
	var before := position
	position = Vector3(at.x, 0.0 if driving else ground, at.y)
	rotation = Vector3(0.0, yaw, 0.0)
	if driving and sinking.drive(self, at, yaw, delta, road):
		visible = true
		return
	if driving and road != null:
		var tilt := CarPose.solve(road, at, yaw, near)
		position.y = tilt.x
		rotation = Vector3(tilt.y, yaw, tilt.z)
	body.motion.set_sitting(boating)
	if boating:  # [BoatFleet] puts the figure at the helm
		visible = true
		return
	if not driving:
		position.y = water.height(position, delta, road)
	var moved := position.distance_to(before) if visible else 0.0
	_show_brake(moved, delta)
	visible = true
	if not driving:
		body.motion.move(moved / delta if delta > 0.0 and moved > 0.001 else 0.0)
		water.pose(self, body, moved / delta if delta > 0.0 else 0.0, delta)
	hop.show_on(body, delta, not driving and water.shown == AvatarSwim.Posture.DRY)


func _show_car(driving: bool) -> void:
	var taxi := mode == PlayerModeSwitch.Mode.TAXI
	var wanted := {} if taxi else taken
	if driving and car != null and (taxi != _taxi or wanted != _built or _changed_type()):
		remove_child(car)
		car.queue_free()
		car = null
	if driving and car == null:
		_build_car(taxi, wanted)
		_shown_plan = {}
	if car_model != null and not _taxi and _built.is_empty() and _shown_plan != car_plan:
		_shown_plan = car_plan.duplicate(true)
		car_model.show_plan(car_plan)
	body.visible = not driving
	if car != null:
		car.visible = driving


## Their own car is another one now ([TuningDesk]).
func _changed_type() -> bool:
	var own := not _taxi and _built.is_empty()
	return own and car_model.model.typ != TuningRules.car_type(car_plan)


## The brake light goes by how they slow down.
func _show_brake(moved: float, delta: float) -> void:
	if _lamps == null or delta <= 0.0 or not is_instance_valid(_lamps):
		return
	var speed := lerpf(_speed, moved / delta, minf(1.0, delta * 8.0))
	_lamps.braking = speed < 0.3 or (_speed - speed) / delta > BRAKING
	_speed = speed


## Their own car in their color, the one taken over [param other], or the taxi they ride in.
func _build_car(taxi: bool, other: Dictionary) -> void:
	_taxi = taxi
	_built = other
	car = Node3D.new()
	car.name = "Auto"
	car.visible = false
	car.add_to_group(SnowTrails.CARS)
	add_child(car)
	car_model = PlayerCarModel.new()
	if taxi:
		car_model.build(car, TaxiLook.COLOR, TaxiLook.TYPE)
		TaxiLook.dress(car, car_model.model)
	elif not other.is_empty():
		car_model.build(car, Color.html(other["farbe"]), StringName(other["typ"]))
	else:
		car_model.build(car, _color, TuningRules.car_type(car_plan))
	_lamps = CarLightSource.new()
	_lamps.setup(car_model.model)
	car.add_child(_lamps)
