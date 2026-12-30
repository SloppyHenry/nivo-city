class_name TrafficVoices
extends Node3D
## Spatial sound of the AI cars: a few 3D voices with rolling tyres and a trace of electric hum
## follow the nearest moving cars. Which car gets a voice decides Rust
## ([code]AmbienceNative.voices[/code]); here the voices only follow their car and set pitch
## and level from its speed.

const NATIVE := &"AmbienceNative"
## Number of voices (the nearest moving cars).
const VOICES := 4
## Cars farther than this (m) get no voice.
const REACH := 45.0
const INTERVAL := 0.25
## Pitch and level by speed.
const PITCH_MIN := 0.6
const PITCH_GAIN := 2.0
const VOICE_DB := -8.0
const IDLE_DB := -24.0
## Speed (m/s) at which a car reaches its full level.
const FULL_SPEED := 12.0
const UNIT_SIZE := 6.0

## City life with the AI traffic ([member CityLife.vehicles], may come later); null = silent.
var life: CityLife = null
## Viewport whose camera is the listener.
var view: Viewport = null

var _players: Array[AudioStreamPlayer3D] = []
var _cars := PackedInt32Array()
var _timer := 0.0


func _ready() -> void:
	if not ClassDB.class_exists(NATIVE):
		set_process(false)
		return
	var wav := load(SoundPaths.ENGINE) as AudioStreamWAV
	if wav == null:
		push_warning("Klangdatei fehlt: %s" % SoundPaths.ENGINE)
		set_process(false)
		return
	var looped := wav.duplicate() as AudioStreamWAV
	looped.loop_mode = AudioStreamWAV.LOOP_FORWARD
	looped.loop_begin = 0
	looped.loop_end = LoopPlayer.frame_count(looped)
	for i: int in VOICES:
		var p := AudioStreamPlayer3D.new()
		p.stream = looped
		p.bus = &"SFX"
		p.unit_size = UNIT_SIZE
		p.max_distance = REACH
		p.volume_db = IDLE_DB
		add_child(p)
		_players.append(p)
		_cars.append(-1)


func _process(delta: float) -> void:
	var traffic := life.vehicles if life != null else null
	if traffic == null:
		return
	_timer -= delta
	if _timer <= 0.0:
		_timer = INTERVAL
		_assign(traffic)
	var cars := traffic.vehicles
	for i: int in _players.size():
		var p := _players[i]
		var c := _cars[i]
		if c < 0 or c >= cars.size() or not is_instance_valid(cars[c]):
			if p.playing:
				p.stop()
			continue
		var v := cars[c]
		p.global_position = v.global_position
		var ratio := clampf(absf(v.driver.speed) / FULL_SPEED, 0.0, 1.0)
		p.pitch_scale = PITCH_MIN + PITCH_GAIN * ratio * 0.5
		p.volume_db = lerpf(IDLE_DB, VOICE_DB, ratio)
		if not p.playing:
			# Somewhere in the loop, so that cars side by side don't sound as one.
			p.play(randf() * p.stream.get_length())


## Which car each voice follows (Rust); a voice that changes car starts anew.
func _assign(traffic: VehicleTraffic) -> void:
	var cam := view.get_camera_3d() if view != null else null
	if cam == null or not cam.is_inside_tree():
		return
	var pos := PackedVector2Array()
	var speed := PackedFloat32Array()
	for v: Vehicle in traffic.vehicles:
		var ok := is_instance_valid(v) and v.is_inside_tree() and v.visible
		pos.append(Vector2(v.global_position.x, v.global_position.z) if ok else Vector2.INF)
		speed.append(v.driver.speed if ok and v.driver != null else 0.0)
	var listener := Vector2(cam.global_position.x, cam.global_position.z)
	var next: PackedInt32Array = ClassDB.class_call_static(
		NATIVE, &"voices", _cars, pos, speed, listener, REACH
	)
	for i: int in mini(next.size(), _players.size()):
		if next[i] != _cars[i]:
			_players[i].stop()
		_cars[i] = next[i]
