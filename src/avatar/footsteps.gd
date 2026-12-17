class_name Footsteps
extends Node
## Footstep sounds of an [Avatar]: a step sounds when a foot bone reaches its
## lowest point. Works the same for the own figure and for other players,
## whose walk animation follows their synced position ([RemotePlayer]).

const FEET: Array[String] = ["Foot.L", "Foot.R"]
## Shortest time between two steps of one foot (s).
const COOLDOWN := 0.2
## Variants per ground kind (files <kind>_0 .. <kind>_n-1).
const VARIANTS := 5
const PITCH := Vector2(0.92, 1.08)
## Running steps are louder (dB).
const RUN_BOOST := 3.0
const RANGE := 25.0

var _avatar: Avatar
var _sound := AudioStreamPlayer3D.new()
var _rng := RandomNumberGenerator.new()
## Per foot: last height above the figure, whether it was sinking, time since its step.
var _last: Array[float] = [0.0, 0.0]
var _sinking: Array[bool] = [false, false]
var _since: Array[float] = [1.0, 1.0]
var _cache: Dictionary = {}


func setup(avatar: Avatar) -> void:
	_avatar = avatar
	_rng.randomize()
	_sound.bus = &"SFX"
	_sound.max_distance = RANGE
	_sound.volume_db = SoundPaths.STEP_DB
	add_child(_sound)


func _process(delta: float) -> void:
	if _avatar == null or not _avatar.is_inside_tree() or not _avatar.motion.is_moving():
		_sinking = [false, false]
		return
	var base := _avatar.global_position.y
	for i: int in FEET.size():
		_since[i] += delta
		var h := _avatar.bone_position(FEET[i]).y - base
		var sinking := h < _last[i]
		if _sinking[i] and not sinking and _since[i] >= COOLDOWN:
			_since[i] = 0.0
			_step(_avatar.bone_position(FEET[i]))
		_sinking[i] = sinking
		_last[i] = h


func _step(at: Vector3) -> void:
	var probe := get_tree().get_first_node_in_group(FootSurface.GROUP) as FootSurface
	var kind := FootSurface.CONCRETE if probe == null else probe.kind_at(at)
	_sound.stream = _stream(kind, _rng.randi_range(0, VARIANTS - 1))
	_sound.pitch_scale = _rng.randf_range(PITCH.x, PITCH.y)
	var boost := RUN_BOOST if _avatar.motion.is_running() else 0.0
	_sound.volume_db = SoundPaths.STEP_DB + boost
	_sound.global_position = at
	_sound.play()


func _stream(kind: String, variant: int) -> AudioStream:
	var path := SoundPaths.STEPS % [kind, variant]
	if not _cache.has(path):
		_cache[path] = load(path) as AudioStream
	return _cache[path]


func _exit_tree() -> void:
	_sound.stop()
