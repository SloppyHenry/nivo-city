class_name Thunder
extends Node
## Plays the thunder of lightning strikes ([Lightning]): as late as the sound needs for the
## distance, from the direction of the strike, each one mixed anew ([ThunderMixer]). Several
## roll over each other and each one dies away in peace; with all voices taken a new one is
## left out instead of cutting one off.

const VOICES := 8
## Thunder heard through walls is quieter by this much (dB).
const WALLS_DB := -14.0
## Every thunder still rolling lowers a new one by this much (dB), so a dense run stays pleasant.
const CROWD_DB := -1.5
## The players stand this far from the listener, towards the strike and a little above (m).
const STAND_M := 20.0
const ABOVE_M := 8.0
## How much of the direction is heard (0 = from everywhere).
const PANNING := 0.6

## 0 inside a building, 1 outside ([WeatherSound] fades it at the door).
var outside := 1.0
var _voices: Array[AudioStreamPlayer3D] = []
var _mixer := ThunderMixer.new()
## Per voice: seconds left, level (dB) and direction of the strike.
var _left := PackedFloat32Array()
var _level := PackedFloat32Array()
var _towards := PackedVector3Array()
var _coming: Array[Dictionary] = []


func _init() -> void:
	for _i in VOICES:
		var voice := AudioStreamPlayer3D.new()
		voice.bus = WeatherSound.BUS
		voice.attenuation_model = AudioStreamPlayer3D.ATTENUATION_DISABLED
		voice.attenuation_filter_cutoff_hz = 20500.0  # the distance is in the sound already
		voice.panning_strength = PANNING
		add_child(voice)
		_voices.append(voice)
	_left.resize(VOICES)
	_level.resize(VOICES)
	_towards.resize(VOICES)


## The flash of [param strike] ([method WeatherSettings.strikes]) was just seen.
func add_strike(strike: Dictionary) -> void:
	(
		_coming
		. append(
			{
				"strike": strike,
				"wait": float(strike["verzoegerung"]),
				"job": _mixer.order(strike),
			}
		)
	)


## Loads what thunder is made of in the background; call it as a storm draws near.
func prepare() -> void:
	_mixer.prepare()


## Thunders heard right now.
func rolling() -> int:
	var n := 0
	for left: float in _left:
		n += 1 if left > 0.0 else 0
	return n


func _process(delta: float) -> void:
	for i in VOICES:
		_left[i] = maxf(_left[i] - delta, 0.0)
	for i: int in range(_coming.size() - 1, -1, -1):
		_coming[i]["wait"] -= delta
		if _coming[i]["wait"] <= 0.0 and _mixer.is_done(_coming[i]["job"]):
			_begin(_coming[i]["strike"], _mixer.collect(_coming[i]["job"]))
			_coming.remove_at(i)
	if rolling() > 0:
		_follow_listener()


func _begin(strike: Dictionary, sound: AudioStream) -> void:
	var at := _left.find(0.0)
	if at < 0 or sound == null:
		return
	var voice := _voices[at]
	voice.stream = sound
	_level[at] = SoundPaths.THUNDER_DB + CROWD_DB * rolling()
	_left[at] = sound.get_length()
	var place: Vector2 = strike["ort"]
	_towards[at] = Vector3(place.x, 0.0, place.y)
	_follow_listener()
	if voice.is_inside_tree():
		voice.play()


func _follow_listener() -> void:
	var camera := get_viewport().get_camera_3d() if is_inside_tree() else null
	var ear := camera.global_position if camera != null else Vector3.ZERO
	for i in VOICES:
		if _left[i] <= 0.0:
			continue
		_voices[i].volume_db = _level[i] + WALLS_DB * (1.0 - outside)
		if camera != null:
			var way := _towards[i] - ear
			way.y = 0.0
			_voices[i].global_position = ear + way.normalized() * STAND_M + Vector3.UP * ABOVE_M
