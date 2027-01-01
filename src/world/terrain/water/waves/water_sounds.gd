class_name WaterSounds
extends Node3D
## Sounds of bodies in the water: wading in step, swim strokes, going in, under and up, a car
## in the water. Made here from filtered noise ([WaterTones]), no recorded files; played on the
## SFX bus, so the existing volume sliders set them.

const BUS := &"SFX"
const VOICES := 5
## Only bodies this close to the camera are heard (m).
const REACH := 35.0
const LOOK_S := 0.1
## Shallower than this (m) is wading, deeper swimming.
const WADE_DEEP := 0.9
const STEP_M := 0.75
## A figure hitting the water faster than this (m/s) booms.
const HARD := 7.0
## A car this deep (m) and still moving (m/s) gurgles while it fills.
const CAR_DEEP := 0.8
const CAR_MOVES := 0.12

var _voices: Array[AudioStreamPlayer3D] = []
var _next := 0
var _look := 0.0
## Body id -> seconds until the next step or stroke.
var _beat := {}


func _ready() -> void:
	for i: int in VOICES:
		var a := AudioStreamPlayer3D.new()
		a.bus = BUS
		a.unit_size = 4.0
		a.max_distance = REACH
		add_child(a)
		_voices.append(a)
	WaterQuery.bodies.entered.connect(_on_entered)
	WaterQuery.bodies.dived.connect(_on_dived)
	WaterQuery.bodies.stroked.connect(_on_stroked)


## Plays [param kind] ([WaterTones.Kind]) at [param pos], [param loud] 0..1, [param pitch].
func play(kind: int, pos: Vector3, loud: float, pitch := 1.0) -> void:
	if not _near(pos):
		return
	var a := _voices[_next]
	_next = (_next + 1) % _voices.size()
	a.stream = WaterTones.get_tone(kind)
	a.volume_db = linear_to_db(clampf(loud, 0.02, 1.0))
	a.pitch_scale = pitch * randf_range(0.92, 1.08)
	a.global_position = pos
	a.play()


func _near(pos: Vector3) -> bool:
	if not is_inside_tree():
		return false
	var cam := get_viewport().get_camera_3d()
	return cam == null or cam.global_position.distance_to(pos) < REACH


func _on_entered(body: Object, pos: Vector3, velocity: Vector3) -> void:
	var fall := maxf(-velocity.y, 0.0) + Vector2(velocity.x, velocity.z).length() * 0.3
	if WaveSources.is_car(body) and fall > 2.0:
		play(WaterTones.Kind.BOOM, pos, clampf(0.35 + fall * 0.06, 0.4, 1.0), 0.85)
		play(WaterTones.Kind.SPLASH, pos, clampf(0.3 + fall * 0.05, 0.3, 0.9), 0.6)
	elif WaveSources.is_car(body):
		play(WaterTones.Kind.PLUNGE, pos, 0.5, 0.6)
	elif fall > HARD:
		play(WaterTones.Kind.BOOM, pos, clampf(fall * 0.05, 0.3, 0.8), 1.5)
		play(WaterTones.Kind.SPLASH, pos, clampf(0.3 + fall * 0.05, 0.3, 1.0))
	elif fall > 1.2:
		play(WaterTones.Kind.SPLASH, pos, clampf(0.3 + fall * 0.08, 0.3, 1.0))
	else:
		play(WaterTones.Kind.WADE, pos, 0.4)


func _on_dived(body: Object, under: bool, pos: Vector3) -> void:
	var size := WaveSources.size_of(body)
	var kind := WaterTones.Kind.PLUNGE if under else WaterTones.Kind.SURFACE
	play(kind, pos, 0.45, 1.0 / sqrt(size))


func _on_stroked(_body: Object, pos: Vector3, strength: float) -> void:
	if strength > 0.5:
		play(WaterTones.Kind.STROKE, pos, 0.2 + 0.18 * strength)


func _process(delta: float) -> void:
	_look -= delta
	if _look > 0.0:
		return
	_look = LOOK_S
	var seen := {}
	for e: WaterOccupants.Entry in WaterQuery.bodies.entries():
		var v := Vector2(e.velocity.x, e.velocity.z).length()
		var quiet := e.under or v < 0.3 or (e.strokes and e.immersion >= WADE_DEEP)
		if not _sinks(e) and quiet:
			continue
		var id := e.body.get_instance_id()
		seen[id] = true
		var t := float(_beat.get(id, 0.0)) - LOOK_S
		if t <= 0.0:
			t = _sound_of(e, v)
		_beat[id] = t
	for id: int in _beat.keys():
		if not seen.has(id):
			_beat.erase(id)


static func _sinks(e: WaterOccupants.Entry) -> bool:
	return WaveSources.is_car(e.body) and e.immersion > CAR_DEEP and e.velocity.length() > CAR_MOVES


## Plays the step, stroke or car wash of [param e]; returns the time to the next one.
func _sound_of(e: WaterOccupants.Entry, v: float) -> float:
	var at := Vector3(e.pos.x, e.level, e.pos.z)
	if _sinks(e):
		play(WaterTones.Kind.GURGLE, at, 0.3 if e.under else 0.55)
		return 1.1
	if WaveSources.is_car(e.body):
		play(WaterTones.Kind.WASH, at, clampf(v * 0.08, 0.15, 0.6), 0.7)
		return 0.9
	if e.immersion < WADE_DEEP:
		play(WaterTones.Kind.WADE, at, clampf(0.2 + v * 0.1, 0.2, 0.6))
		return clampf(STEP_M / v, 0.3, 0.9)
	play(WaterTones.Kind.STROKE, at, 0.35)
	return WaveSources.stroke_period(v)
