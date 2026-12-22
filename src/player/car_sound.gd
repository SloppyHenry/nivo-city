class_name CarSound
extends Node
## Sound of a driven car, made sample by sample in Rust ([code]CarSoundNative[/code]): the
## engine (firing pulses through a virtual gearbox) or the electric whine, tyres rolling,
## wind, brakes and skidding. Phases and control values glide, so nothing clicks and
## nothing loops. Without the Rust library the old engine loop plays, pitched by speed.

const NATIVE := &"CarSoundNative"
## Sample rate of the generator (Hz) and how much sound is buffered ahead (s).
const RATE: float = 32000.0
const BUFFER_S: float = 0.12
## Overall level of the made sound (dB).
const LEVEL_DB: float = -4.0
## Fallback loop: base pitch, rise with speed, idle volume.
const PITCH_MIN: float = 0.6
const PITCH_GAIN: float = 2.2
const IDLE_DB: float = -22.0

## The player: a generator, or the fallback loop.
var player: AudioStreamPlayer = null
var _native: RefCounted = null


## Starts the sound of vehicle type [param typ] on the SFX bus.
func start(typ: StringName) -> void:
	if ClassDB.class_exists(NATIVE):
		_native = ClassDB.instantiate(NATIVE) as RefCounted
		_native.call(&"configure", String(typ), RATE)
		var gen := AudioStreamGenerator.new()
		gen.mix_rate = RATE
		gen.buffer_length = BUFFER_S
		player = AudioStreamPlayer.new()
		player.name = "Motor"
		player.stream = gen
		player.bus = &"SFX"
		player.volume_db = LEVEL_DB
		add_child(player)
		player.play()
		_feed()
		return
	var loop := LoopPlayer.new()
	loop.name = "Motor"
	player = loop
	add_child(loop)
	loop.start_loop(SoundPaths.ENGINE, &"SFX", SoundPaths.ENGINE_DB)


## What the car does: speed and top speed (m/s), throttle (-1..1), braking and [param feel]
## from [method CarPhysics.feel] (skid, wheel spin, braking, airborne, ...; may be empty).
func drive(
	speed: float, top: float, throttle: float, braking: bool, feel := PackedFloat32Array()
) -> void:
	if _native != null:
		var gas := maxf(throttle, 0.0) if speed >= -0.5 else absf(throttle)
		var skid := feel[0] if feel.size() > 3 else 0.0
		var spin := feel[1] if feel.size() > 3 else 0.0
		var air := feel.size() > 3 and feel[3] > 0.5
		_native.call(&"drive", speed, top, gas, braking, skid, spin, air)
		return
	if player == null:
		return
	var ratio: float = absf(speed) / maxf(1.0, top)
	player.pitch_scale = PITCH_MIN + PITCH_GAIN * ratio
	player.volume_db = lerpf(IDLE_DB, SoundPaths.ENGINE_DB, clampf(ratio * 2.0, 0.0, 1.0))


func _process(_delta: float) -> void:
	_feed()


## Tops up the generator buffer.
func _feed() -> void:
	if _native == null or player == null or not player.playing:
		return
	var playback := player.get_stream_playback() as AudioStreamGeneratorPlayback
	if playback == null:
		return
	var n := playback.get_frames_available()
	if n > 0:
		playback.push_buffer(_native.call(&"fill", n))
