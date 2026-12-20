class_name AvatarMotion
extends Node
## Standing, walking, running and the reactions while changing clothes: Blender clips plus tweened
## look movements through the LookModifier.

const IDLE := "stehen"
const FIDGETS: Array[String] = ["umschauen", "warten", "strecken"]
const FADE := 0.25
const WALK := "gehen"
const RUN := "rennen"
const SIT := "sitzen"
## Below this speed (m/s) the figure stands; above [constant RUN_FROM] it runs.
const STILL := 0.15
const RUN_FROM := 3.0
## Speed (m/s) the clips match at playback speed 1 (stride of the Blender figure).
const WALK_PACE := 1.45
const RUN_PACE := 3.6
## Reaktion je Kategorie: Blick [Brust, Hals, Kopf], Haltezeit, Gesicht, Clip danach.
const REACTIONS: Dictionary = {
	"oberteil":
	{
		"look": [0.2, 0.25, 0.45],
		"hold": 1.0,
		"face": "ueberrascht",
		"then": "froh",
		"clip": "nicken"
	},
	"outfit":
	{
		"look": [0.25, 0.25, 0.45],
		"hold": 1.0,
		"face": "ueberrascht",
		"then": "froh",
		"clip": "jubeln"
	},
	"jacke": {"look": [0.2, 0.25, 0.4], "hold": 0.9, "face": "cool", "then": "cool", "clip": ""},
	"hose":
	{"look": [0.35, 0.3, 0.5], "hold": 1.0, "face": "ueberrascht", "then": "froh", "clip": ""},
	"schuhe":
	{"look": [0.55, 0.35, 0.6], "hold": 1.2, "face": "sterne", "then": "froh", "clip": "springen"},
	"accessoires":
	{"look": [0.0, 0.0, 0.0], "hold": 0.0, "face": "lachen", "then": "froh", "clip": "jubeln"},
	"koerper":
	{"look": [0.0, 0.0, 0.0], "hold": 0.0, "face": "froh", "then": "froh", "clip": "strecken"},
	"gesicht": {"look": [0.0, 0.0, 0.0], "hold": 0.0, "face": "", "then": "", "clip": "nicken"},
}

var _player: AnimationPlayer
var _look: LookModifier
var _face: MonitorFace
var _tween: Tween
var _idle_timer: float = 6.0
var _moving: bool = false
var _sitting: bool = false


func setup(player: AnimationPlayer, look: LookModifier, face: MonitorFace) -> void:
	if _player != null and is_instance_valid(_player):
		if _player.animation_finished.is_connected(_on_finished):
			_player.animation_finished.disconnect(_on_finished)
	_player = player
	_look = look
	_face = face
	if _player != null:
		if not _player.animation_finished.is_connected(_on_finished):
			_player.animation_finished.connect(_on_finished)
		if _player.has_animation(IDLE):
			_player.play(IDLE)


## Switches between sitting (e.g. bar stool) and standing.
func set_sitting(sit: bool) -> void:
	if _sitting == sit or _player == null:
		return
	_sitting = sit
	_moving = false
	_player.speed_scale = 1.0
	if _sitting:
		var clip := SIT if _player.has_animation(SIT) else IDLE
		_player.play(clip, FADE)
	else:
		_player.play(IDLE, FADE)


## Moves at [param speed] m/s (negative = backwards); 0 makes the figure stand again.
func move(speed: float) -> void:
	if _player == null or _sitting:
		return
	if absf(speed) < STILL:
		if _moving:
			_moving = false
			_player.speed_scale = 1.0
			_player.play(IDLE, FADE)
		return
	_moving = true
	var clip := gait(speed)
	if _player.current_animation != clip:
		_player.play(clip, FADE)
	_player.speed_scale = speed / (RUN_PACE if clip == RUN else WALK_PACE)


## Whether the figure walks or runs right now.
func is_moving() -> bool:
	return _moving and not _sitting


## Whether the figure runs right now.
func is_running() -> bool:
	return is_moving() and _player != null and _player.current_animation == RUN


## Gait for [param speed] in m/s.
static func gait(speed: float) -> String:
	return RUN if absf(speed) > RUN_FROM else WALK


## Reaction to a change in [param slot].
func react(slot: String) -> void:
	_idle_timer = 8.0
	if slot == "haare" or slot == "kopf":
		_mirror_moment()
		return
	var r: Dictionary = REACTIONS.get(slot, REACTIONS["accessoires"])
	if str(r["face"]) != "":
		_face.flash(str(r["face"]), 1.0 + float(r["hold"]))
	elif slot != "gesicht":
		_face.talk(0.8)
	var look: Array = r["look"]
	_new_tween()
	if float(r["hold"]) > 0.0:
		_tween_look(look[0], look[1], look[2], 0.0, 0.0, 0.35)
		_tween.tween_interval(float(r["hold"]))
		_tween_look(0.0, 0.0, 0.0, 0.0, 0.0, 0.4)
	_tween.tween_callback(_play_clip.bind(str(r["clip"])))


## Hair/head: turn to one side, tilt the head as if in front of a mirror, then turn to the other side.
func _mirror_moment() -> void:
	_face.flash("cool", 2.4)
	_new_tween()
	_tween_look(0.0, 0.0, -0.1, 0.25, 0.5, 0.35)
	_tween.tween_interval(0.5)
	_tween_look(0.0, 0.0, -0.1, -0.25, -0.5, 0.45)
	_tween.tween_interval(0.5)
	_tween_look(0.0, 0.0, 0.0, 0.0, 0.0, 0.4)
	_tween.tween_callback(_face.flash.bind("zwinkern", 0.5))


func _process(delta: float) -> void:
	if _player == null:
		return
	_idle_timer -= delta
	if _idle_timer <= 0.0 and _player.current_animation == IDLE:
		_idle_timer = randf_range(7.0, 12.0)
		_play_clip(FIDGETS[randi() % FIDGETS.size()])


func _play_clip(clip: String) -> void:
	if clip == "" or not _player.has_animation(clip):
		return
	_player.play(clip, FADE)


func _on_finished(_name: StringName) -> void:
	# Sitting clips play once and must hold their last (seated) frame.
	if _sitting:
		return
	_player.play(IDLE, FADE)


func _new_tween() -> void:
	if _tween:
		_tween.kill()
	_tween = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


func _tween_look(chest: float, neck: float, head: float, roll: float, yaw: float, t: float) -> void:
	if _look == null:
		return
	_tween.set_parallel(true)
	_tween.tween_property(_look, "chest_pitch", chest, t)
	_tween.tween_property(_look, "neck_pitch", neck, t)
	_tween.tween_property(_look, "head_pitch", head, t)
	_tween.tween_property(_look, "head_roll", roll, t)
	_tween.tween_property(_look, "head_yaw", yaw, t)
	_tween.set_parallel(false)
