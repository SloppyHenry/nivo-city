class_name UnderwaterSound
extends Node
## Sound under water: city, traffic and music go dull and quieter (a low-pass and a damper on
## the Music, SFX and Ambience buses, so the volume sliders keep working), a soft own rush and
## now and then a bubbling. Coming up, in the pause menu or when the node leaves (mode change),
## everything is back at once.

const BUSES: Array[StringName] = [&"Music", &"SFX", &"Ambience"]
const CUTOFF_HZ := 650.0
const DAMP_DB := -9.0
const MIX_RATE := 22050.0
## Loudness of the own rush (linear) and the mean gap between bubbles (s).
const RUSH := 0.05
const BUBBLE_GAP := 2.4
const RUSH_GAIN := RUSH * 6.0
const FX_NAME := "Unterwasser"

## Wanted by the camera: under water now.
var wanted := false
## Applied state: buses muffled now.
var muffled := false
var _player: AudioStreamPlayer
var _playback: AudioStreamGeneratorPlayback
var _brown := 0.0
var _bubble_t := 0.0
var _bubble_len := 0.0
var _rng := RandomNumberGenerator.new()


## Whether the buses should be muffled.
static func should_muffle(under: bool, paused: bool) -> bool:
	return under and not paused


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_rng.seed = 453


## Called by the camera's look; the state is applied in [method _process], also during pause.
func update(under: bool, _delta: float, _paused: bool) -> void:
	wanted = under


func _process(delta: float) -> void:
	var on := should_muffle(wanted and is_inside_tree(), get_tree().paused)
	if on != muffled:
		_apply(on)
	if muffled:
		_fill(delta)


func _exit_tree() -> void:
	_apply(false)


func _apply(on: bool) -> void:
	muffled = on
	for bus: StringName in BUSES:
		var index := AudioServer.get_bus_index(bus)
		if index < 0:
			continue
		var at := _effect_index(index)
		if at < 0 and on:
			at = _add_effects(index)
		if at >= 0:
			AudioServer.set_bus_effect_enabled(index, at, on)
			AudioServer.set_bus_effect_enabled(index, at + 1, on)
	if on and _player == null and is_inside_tree():
		_make_player()
	if _player != null and _player.is_inside_tree():
		if on:
			_player.play()
			_playback = _player.get_stream_playback() as AudioStreamGeneratorPlayback
		else:
			_player.stop()
			_playback = null


static func _effect_index(bus: int) -> int:
	for i: int in AudioServer.get_bus_effect_count(bus):
		var fx := AudioServer.get_bus_effect(bus, i)
		if fx is AudioEffectLowPassFilter and fx.resource_name == FX_NAME:
			return i
	return -1


static func _add_effects(bus: int) -> int:
	var low := AudioEffectLowPassFilter.new()
	low.resource_name = FX_NAME
	low.cutoff_hz = CUTOFF_HZ
	var damp := AudioEffectAmplify.new()
	damp.volume_db = DAMP_DB
	var at := AudioServer.get_bus_effect_count(bus)
	AudioServer.add_bus_effect(bus, low, at)
	AudioServer.add_bus_effect(bus, damp, at + 1)
	return at


func _make_player() -> void:
	var gen := AudioStreamGenerator.new()
	gen.mix_rate = MIX_RATE
	gen.buffer_length = 0.25
	_player = AudioStreamPlayer.new()
	_player.stream = gen
	_player.bus = &"Master"
	_player.volume_db = -6.0
	add_child(_player)


## Brown noise for the rush plus short rising chirps for bubbles (made here, no sound file).
func _fill(_delta: float) -> void:
	if _playback == null:
		return
	var frames := _playback.get_frames_available()
	for i: int in frames:
		_brown = clampf(_brown * 0.995 + _rng.randf_range(-1.0, 1.0) * 0.02, -1.0, 1.0)
		var v := _brown * RUSH_GAIN
		v += _bubble()
		_playback.push_frame(Vector2(v, v))


func _bubble() -> float:
	if _bubble_len <= 0.0:
		if _rng.randf() < 1.0 / (BUBBLE_GAP * MIX_RATE):
			_bubble_len = _rng.randf_range(0.04, 0.09)
			_bubble_t = 0.0
		return 0.0
	_bubble_t += 1.0 / MIX_RATE
	_bubble_len -= 1.0 / MIX_RATE
	var f := 300.0 + _bubble_t * 9000.0
	return sin(TAU * f * _bubble_t) * 0.08 * exp(-_bubble_t * 30.0)
