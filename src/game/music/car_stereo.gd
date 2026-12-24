class_name CarStereo
extends Node3D
## Music from the tuned cars of other players: the server says which track sounds since when and
## how big the stereo is (`auto_musik` in the `profil`, native/rust/src/leben/auto_musik.rs), this
## plays it at the car. Houses in between and the walls of a building muffle it. At most
## [constant MOST] cars sound at once, the nearest ones. The cones and light strips of the
## stereos follow the beat, also in the own car.

const MOST := 3
## Heard up to here (m) by size of the stereo, and what it adds to the bass (gain).
const REACH: Array[float] = [0.0, 15.0, 30.0, 50.0]
const BASS: Array[float] = [1.0, 1.0, 1.6, 2.4]
const BASS_HZ := 140.0
const LEVEL_DB := 2.0
## What gets through in the open, round a house and into a building (Hz), and how much
## quieter (dB).
const OPEN := Vector2(18000.0, 0.0)
const HOUSE := Vector2(900.0, -5.0)
const INSIDE := Vector2(320.0, -9.0)
## Behind the own music.
const OWN_MUSIC_DB := -8.0
const SILENT_DB := -60.0
const FADE_DB_S := 40.0
const FADE_HZ := 4.0
const TICK_S := 0.3
const DRIFT_MS := 1500
## The beat is shown on cars up to here (m).
const PULSE_REACH := 30.0

var client: GameClient
var others: RemotePlayers
var modes: PlayerModeSwitch
## The own parked or driven car; null without one.
var own_car: Callable = func() -> PlayerCar: return null
## Player id -> what their car plays; and where loud cars are while indoors.
var _playing: Dictionary[String, Dictionary] = {}
var _street: Dictionary[String, Vector3] = {}
var _slots: Array[CarStereoVoice] = []
var _until := 0.0


## Adds it to the world [param world] ([GameSetup]).
static func wire(world: Node, p_client: GameClient, p_others: RemotePlayers) -> void:
	if not MusicRules.available():
		return
	var out := CarStereo.new()
	out.name = "CarStereo"
	out.client = p_client
	out.others = p_others
	out.modes = world.get_node("PlayerModeSwitch") as PlayerModeSwitch
	var drive := world.get_node("DriveController") as DriveController
	out.own_car = func() -> PlayerCar: return drive.own
	p_others.get_parent().add_child(out)
	p_client.stereo_received.connect(out.set_music)
	p_client.stereos_near.connect(out.set_street)


func _ready() -> void:
	for i: int in MOST:
		var voice := CarStereoVoice.new()
		voice.setup(i)
		add_child(voice)
		_slots.append(voice)
	AudioApplier.apply(Settings.data.audio)


## What the car of [param player_id] plays outside; {} = nothing.
func set_music(player_id: String, music: Dictionary) -> void:
	if music.is_empty() or not music.has("titel"):
		_playing.erase(player_id)
		var figure := others.figure(player_id)
		if figure != null and figure.car_model != null:
			figure.car_model.look.pulse(0.0)
	elif _playing.has(player_id) or _playing.size() < RemotePlayers.MAX_PROFILES:
		_playing[player_id] = music
	_until = 0.0


## Loud cars in the street ([StereoBroadcast]) while the player is in a building.
func set_street(list: Array) -> void:
	_street.clear()
	for raw: Variant in list:
		var spot := ServerSections.spot(raw)
		if raw is Dictionary and raw.get("id") is String and not spot.is_empty():
			_street[str(raw["id"])] = Vector3(spot["x"], 1.0, spot["z"])


func _process(delta: float) -> void:
	_pulse()
	if _playing.is_empty():
		for voice: CarStereoVoice in _slots:
			voice.release()
		return
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	_until -= delta
	if _until <= 0.0:
		_until = TICK_S
		_choose(cam.global_position)
	var quiet := OWN_MUSIC_DB if bool(client.state.music.get("hoerbar", false)) else 0.0
	for voice: CarStereoVoice in _slots:
		if voice.player_id.is_empty():
			continue
		var at := _place_of(voice.player_id)
		if at.is_finite():
			voice.global_position = at
		var wall := wall_between(cam.global_position, voice.global_position)
		voice.advance(delta, wall, quiet)


## Gives the nearest audible cars a voice; those that had one keep it.
func _choose(ear: Vector3) -> void:
	var near: Array[String] = []
	if Settings.data.audio.other_cars > 0.0:
		near = nearest(ear)
	for voice: CarStereoVoice in _slots:
		if voice.player_id in near:
			voice.tune(_playing[voice.player_id], MusicRules.server_ms(client.state.music))
			near.erase(voice.player_id)
		else:
			voice.release()
	for voice: CarStereoVoice in _slots:
		if voice.player_id.is_empty() and not near.is_empty():
			var id: String = near.pop_front()
			voice.player_id = id
			voice.global_position = _place_of(id)
			voice.tune(_playing[id], MusicRules.server_ms(client.state.music))


## Ids of the cars heard at [param ear], at most [constant MOST], the nearest first.
func nearest(ear: Vector3) -> Array[String]:
	var far: Dictionary[String, float] = {}
	for id: String in _playing:
		var at := _place_of(id)
		if at.is_finite() and at.distance_to(ear) < reach_of(_playing[id]):
			far[id] = at.distance_to(ear)
	var out: Array[String] = []
	out.assign(far.keys())
	out.sort_custom(func(a: String, b: String) -> bool: return far[a] < far[b])
	return out.slice(0, MOST)


static func reach_of(music: Dictionary) -> float:
	return REACH[clampi(int(music.get("stufe", 0)), 0, REACH.size() - 1)]


## Where the car of [param id] is heard; infinite if it isn't.
func _place_of(id: String) -> Vector3:
	var figure := others.figure(id)
	if figure != null and figure.visible and figure.car != null and figure.car.visible:
		return figure.global_position + Vector3.UP
	return _street.get(id, Vector3.INF)


## What a house between [param ear] and [param car] lets through (Hz, dB).
func wall_between(ear: Vector3, car: Vector3) -> Vector2:
	if not ServerPlace.same(client.place, {}):
		return INSIDE
	if modes == null or modes.avatar == null:
		return OPEN
	var a := Vector2(ear.x, ear.z)
	var b := Vector2(car.x, car.z)
	for lot: Rect2 in modes.avatar.lots:
		if crosses(lot, a, b):
			return HOUSE
	return OPEN


## Whether the way from [param a] to [param b] leads through [param lot].
static func crosses(lot: Rect2, a: Vector2, b: Vector2) -> bool:
	if not lot.intersects(Rect2(a, Vector2.ZERO).expand(b).grow(0.01)):
		return false
	if lot.has_point(a) or lot.has_point(b):
		return true
	var p := lot.position
	var q := lot.end
	return (
		Geometry2D.segment_intersects_segment(a, b, p, q) != null
		or Geometry2D.segment_intersects_segment(a, b, Vector2(p.x, q.y), Vector2(q.x, p.y)) != null
	)


## Cones and strips of all playing stereos close by on the beat.
func _pulse() -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var now := MusicRules.server_ms(client.state.music)
	for id: String in _playing:
		var figure := others.figure(id)
		if figure == null or figure.car_model == null or figure.car == null:
			continue
		if figure.global_position.distance_to(cam.global_position) < PULSE_REACH:
			var music := _playing[id]
			figure.car_model.look.pulse(kick(str(music["titel"]), now - int(music["beginn_ms"])))
	var own: PlayerCar = own_car.call()
	if own == null or own.parts == null or not modes.mode == PlayerModeSwitch.Mode.AUTO:
		return
	var music := client.state.music
	if bool(music.get("hoerbar", false)) and str(music.get("ort", "")) == "fahrzeug":
		var since := now - int(music.get("jetzt_ms", now)) + int(music.get("position_ms", 0))
		own.parts.look.pulse(kick(str(music.get("titel", "")), since))


## How far the cones are out at [param pos_ms] of track [param title]: 1 on the beat.
static func kick(title: String, pos_ms: int) -> float:
	var beat := MusicRules.beat(title, pos_ms)
	return pow(1.0 - clampf(beat.x, 0.0, 1.0), 2.0) * beat.y
