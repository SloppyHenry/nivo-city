class_name DistrictAmbience
extends Node
## Ambience per district: a fixed set of loops on the Ambience bus whose levels come from
## Rust ([code]AmbienceNative[/code], [DistrictAmbienceMap]) a few times per second and are
## faded here every frame; rare single sounds (train, ship's horn, owl, dog) on top.
## Without the native library only the old city loop plays, as before.

enum Place { OUTSIDE, CAR, INDOORS, MENU }

const BUS := &"Ambience"
## Loops in the layer order of Rust (base, traffic, crowd, residential, industry,
## crickets, birds, water).
const LAYERS: Array[String] = [
	SoundPaths.AMBIENCE,
	SoundPaths.AMB_TRAFFIC,
	SoundPaths.AMB_CROWD,
	SoundPaths.AMB_RESIDENTIAL,
	SoundPaths.AMB_INDUSTRY,
	SoundPaths.AMB_CRICKETS,
	SoundPaths.AMB_BIRDS,
	SoundPaths.AMB_WATER,
]
## Single sounds in the event order of Rust (train, ship's horn, owl, dog).
const EVENTS: Array[String] = [
	SoundPaths.AMB_TRAIN, SoundPaths.AMB_SHIP_HORN, SoundPaths.AMB_OWL, SoundPaths.DOG_BARKS[1]
]
## Seconds between two evaluations in Rust.
const INTERVAL := 0.25
## Below this gain a loop is silent (dB).
const SILENT_DB := -60.0
## Levels follow the Rust values this fast (per second, share of the gap).
const FOLLOW := 6.0
## Time of day and season without a weather view (menu tools, tests).
const DEFAULT_HOURS := 23.0
const DEFAULT_SEASON := "winter"
const PITCH_SPREAD := Vector2(0.9, 1.08)

## Viewport whose camera is the listener.
var view: Viewport = null
## Where the listener is ([enum Place]); set from outside (car, door, menu).
var place: Place = Place.OUTSIDE
## Last gains from Rust (linear, one per loop).
var gains := PackedFloat32Array()

var _native: RefCounted = null
var _in_car := false
var _indoors := false
var _loops: Array[LoopPlayer] = []
var _events: Array[AudioStreamPlayer] = []
var _timer := 0.0
var _rng := RandomNumberGenerator.new()


## Creates the ambience and the AI car voices for the game world [param world] and
## connects them with the mode switch (car) and the interiors (indoors).
static func attach(world: Node) -> DistrictAmbience:
	var sub := world.get_node("PixelViewport/SubViewport") as SubViewport
	var streets := sub.get_node("Scene3D/Streets") as StreetBuilder
	var amb := DistrictAmbience.new()
	amb.name = "Ambience"
	world.add_child(amb)
	amb.setup(streets.plan, streets.ground, sub)
	var modes := world.get_node_or_null("PlayerModeSwitch") as PlayerModeSwitch
	if modes != null:
		modes.mode_changed.connect(amb.on_mode_changed)
	var interiors := world.get_node_or_null("InteriorGame") as InteriorGame
	if interiors != null:
		interiors.place_changed.connect(amb.on_place_changed)
	var voices := TrafficVoices.new()
	voices.name = "TrafficVoices"
	voices.life = sub.get_node("Scene3D/CityLife") as CityLife
	voices.view = sub
	sub.get_node("Scene3D").add_child(voices)
	return amb


## The player changed between bird, on foot, car and taxi.
func on_mode_changed(mode: PlayerModeSwitch.Mode) -> void:
	_in_car = mode == PlayerModeSwitch.Mode.AUTO or mode == PlayerModeSwitch.Mode.TAXI
	_update_place()


## The player entered ({gebaeude, stock}) or left ({}) a building.
func on_place_changed(where: Dictionary) -> void:
	_indoors = not where.is_empty()
	if is_inside_tree():
		get_tree().call_group(WeatherView.GROUP, &"set_indoors", _indoors)
	_update_place()


func _update_place() -> void:
	if place == Place.MENU:
		return
	place = Place.INDOORS if _indoors else (Place.CAR if _in_car else Place.OUTSIDE)


## Loads all loops (silent) and the map; [param plan] and [param ground] may be null.
func setup(plan: StreetPlanData, ground: GroundHeight, p_view: Viewport) -> void:
	view = p_view
	_native = DistrictAmbienceMap.build(plan, ground)
	_rng.randomize()
	var paths: Array[String] = LAYERS if _native != null else [SoundPaths.AMBIENCE]
	for path: String in paths:
		var loop := LoopPlayer.new()
		add_child(loop)
		loop.start_loop(path, BUS, SILENT_DB)
		_loops.append(loop)
	if _native == null:
		_loops[0].volume_db = SoundPaths.AMBIENCE_DB
		return
	for path: String in EVENTS:
		var one := AudioStreamPlayer.new()
		one.stream = load(path) as AudioStream
		one.bus = BUS
		add_child(one)
		_events.append(one)
	_evaluate(0.0)


func _process(delta: float) -> void:
	if _native == null:
		return
	_timer -= delta
	if _timer <= 0.0:
		_timer = INTERVAL
		_evaluate(INTERVAL)
	var k := minf(delta * FOLLOW, 1.0)
	for i: int in mini(_loops.size(), gains.size()):
		var full := SoundPaths.AMBIENCE_DB if i == 0 else SoundPaths.AMB_LAYER_DB
		_loops[i].volume_db = lerpf(_loops[i].volume_db, to_db(gains[i], full), k)


## Volume of a loop for the gain [param gain], at 1 the level [param full_db].
static func to_db(gain: float, full_db := SoundPaths.AMBIENCE_DB) -> float:
	if gain <= 0.001:
		return SILENT_DB
	return maxf(full_db + linear_to_db(gain), SILENT_DB)


func _evaluate(dt: float) -> void:
	var at := _listener()
	var w := _weather()
	gains = _native.call(
		&"update", at.x, at.z, dt, w["hours"], w["regen"], w["schnee"], w["season"], int(place)
	)
	var hit: PackedFloat32Array = _native.call(&"next_event", _rng.randf(), dt)
	if hit[0] >= 0.0:
		_play(int(hit[0]), hit[1])


func _play(index: int, gain: float) -> void:
	var one := _events[index]
	if one.playing or one.stream == null:
		return
	one.volume_db = SoundPaths.AMB_EVENT_DB + linear_to_db(maxf(gain, 0.001))
	one.pitch_scale = _rng.randf_range(PITCH_SPREAD.x, PITCH_SPREAD.y)
	one.play()


func _listener() -> Vector3:
	if view == null:
		return Vector3.ZERO
	var cam := view.get_camera_3d()
	return cam.global_position if cam != null and cam.is_inside_tree() else Vector3.ZERO


## Clock, rain, snow and season from the weather view, defaults without one.
func _weather() -> Dictionary:
	var out := {"hours": DEFAULT_HOURS, "regen": 0.0, "schnee": 0.0, "season": DEFAULT_SEASON}
	var node := get_tree().get_first_node_in_group(WeatherView.GROUP) as WeatherView
	if node == null:
		return out
	out["regen"] = float(node.now.get("regen", 0.0))
	out["schnee"] = float(node.now.get("schnee", 0.0))
	if node.clock.is_valid():
		out["hours"] = SaveGame.clock_hours(float(node.clock.call()))
	if node.settings.is_valid():
		out["season"] = str((node.settings.call() as Dictionary).get("jahreszeit", DEFAULT_SEASON))
	return out
