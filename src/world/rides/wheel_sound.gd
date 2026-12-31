class_name WheelSound
extends Node3D
## Sounds of a big wheel: its drive hums with the speed, a gong announces.

const HEAR_M := 60.0
## Fastest rim speed (m/s).
const FULL := 0.9
const DRIVE := "pumpe"
const DRIVE_AT := Vector3(0.0, 8.0, 0.0)
const GONG_AT := Vector3(0.0, 9.0, 5.0)

var _hum := AudioStreamPlayer3D.new()
var _gong := AudioStreamPlayer3D.new()
var _talked := false


func _init() -> void:
	for player: AudioStreamPlayer3D in [_hum, _gong]:
		player.bus = &"SFX"
		player.max_distance = HEAR_M
		player.unit_size = 5.0
		add_child(player)
	_hum.position = DRIVE_AT
	_gong.position = GONG_AT


## [param speed] at the rim, whether somebody [param talks], and where the ear is.
func run(speed: float, talks: bool, ear: Vector3) -> void:
	var level := speed / FULL if ear.distance_to(DRIVE_AT) < HEAR_M else 0.0
	if level < 0.02:
		_hum.stop()
	else:
		if not _hum.playing:
			_hum.stream = WorksTones.tone(DRIVE)
			_hum.play()
		_hum.volume_db = WorksTones.loudness(DRIVE) - 4.0 + linear_to_db(level)
		_hum.pitch_scale = 0.6 + 0.3 * level
	if talks and not _talked:
		_gong.stream = WorksTones.tone("gong")
		_gong.volume_db = WorksTones.loudness("gong")
		_gong.play()
	_talked = talks
