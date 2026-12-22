class_name CarSignals
extends Node3D
## What AI cars signal (Rust `traffic_signals`, bits as [TrafficCodec]): the horn from the
## few honking cars nearest the camera, blinking hazard lights, blue light. Host and guest
## show the same, the guest from the car signal byte.

## Honking cars heard at once, and only within this distance (m).
const HORNS := 3
const HEAR_M := 70.0
## Lights at once, blink rate (Hz), light height above the car (m).
const LAMPS := 6
const BLINK_HZ := 1.5
const LAMP_Y := 1.6
const LAMP_RANGE := 7.0
const LAMP_ENERGY := 2.5
const HORN_DB := -6.0

var _horns: Array[AudioStreamPlayer3D] = []
var _lamps: Array[OmniLight3D] = []
var _was: Dictionary[int, bool] = {}
var _time := 0.0


## The signal node of [param traffic] (made on first use).
static func of(traffic: Node) -> CarSignals:
	var found := traffic.get_node_or_null(^"CarSignals") as CarSignals
	if found != null:
		return found
	var s := CarSignals.new()
	s.name = "CarSignals"
	traffic.add_child(s)
	return s


func _ready() -> void:
	var stream := load(SoundPaths.HORN) as AudioStream
	for _i: int in HORNS:
		var p := AudioStreamPlayer3D.new()
		p.stream = stream
		p.volume_db = HORN_DB
		p.max_distance = HEAR_M
		add_child(p)
		_horns.append(p)
	for _i: int in LAMPS:
		var l := OmniLight3D.new()
		l.omni_range = LAMP_RANGE
		l.light_energy = LAMP_ENERGY
		l.visible = false
		add_child(l)
		_lamps.append(l)


## Shows [param flags] (one byte per car in the order of [param cars]).
func show_flags(cars: Array[Vehicle], flags: PackedByteArray, delta: float) -> void:
	_time += delta
	if not is_inside_tree():
		return
	var cam := get_viewport().get_camera_3d()
	var eye := cam.global_position if cam != null else Vector3.ZERO
	var honking: Array[Vehicle] = []
	var lit: Array[Vehicle] = []
	for i: int in mini(cars.size(), flags.size()):
		var f := flags[i]
		var v := cars[i]
		if f == 0 or not is_instance_valid(v) or v.global_position.distance_to(eye) > HEAR_M:
			_was.erase(i)
			continue
		if f & TrafficCodec.HONK != 0 and not _was.get(i, false):
			honking.append(v)
		_was[i] = f & TrafficCodec.HONK != 0
		if f & (TrafficCodec.HAZARD | TrafficCodec.SIREN) != 0:
			lit.append(v)
	_play(honking)
	_light(lit, cars, flags)


func _play(honking: Array[Vehicle]) -> void:
	for v: Vehicle in honking:
		for p: AudioStreamPlayer3D in _horns:
			if not p.playing:
				p.global_position = v.global_position
				p.pitch_scale = 0.9 + float(v.get_instance_id() % 5) * 0.05
				p.play()
				break


func _light(lit: Array[Vehicle], cars: Array[Vehicle], flags: PackedByteArray) -> void:
	var on := fmod(_time * BLINK_HZ, 1.0) < 0.5
	for k: int in _lamps.size():
		var l := _lamps[k]
		l.visible = k < lit.size() and on
		if not l.visible:
			continue
		var v := lit[k]
		var siren := flags[cars.find(v)] & TrafficCodec.SIREN != 0
		l.light_color = NeonPalette.NEON_ORANGE
		if siren:
			l.light_color = (
				NeonPalette.NEON_CYAN if fmod(_time * 4.0, 1.0) < 0.5 else NeonPalette.TAILLIGHT
			)
		l.global_position = v.global_position + Vector3.UP * LAMP_Y
