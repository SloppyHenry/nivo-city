class_name AvatarMotion
extends Node
## Standing, walking, running and the reactions while changing clothes: Blender clips plus tweened
## look movements ([LookMoves]).

const IDLE := "stehen"
const FADE := 0.25
const WALK := "gehen"
const RUN := "rennen"
const SIT := "sitzen"
const JUMP := "springen"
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
var _look := LookMoves.new(self)
var _face: MonitorFace
var _idle_timer: float = 6.0
var _moving: bool = false
var _sitting: bool = false
var _airborne: bool = false
## Water clip shown instead of standing and walking ([SwimMotion]); empty = on land.
var _water := &""
## Tool in the hands while swimming ([DiveGear]): its id, "" for none.
var water_tool := ""
## Fins on the feet: wide slow kicks at the surface.
var water_fins := false
## Situation for the idle gestures ([IdleGestures]): `func() -> Dictionary`, e.g.
## `{"kalt": true}`; unset = none (other players' figures, the editor stage).
var context: Callable = Callable()
## Seconds the figure has stood still; the last idle gesture (never twice in a row).
var _stood: float = 0.0
var _last_gesture: String = ""
var _gesturing: bool = false
var _rng := RandomNumberGenerator.new()


func setup(player: AnimationPlayer, look: LookModifier, face: MonitorFace) -> void:
	if _player != null and is_instance_valid(_player):
		if _player.animation_finished.is_connected(_on_finished):
			_player.animation_finished.disconnect(_on_finished)
	_player = player
	_water = &""
	_look.look = look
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
	hold(SIT if sit and _player.has_animation(SIT) else IDLE)
	_sitting = sit
	if not sit:
		lean(0.0)


## Leans forward from the hips by [param angle] (rad), until the figure gets up.
func lean(angle: float) -> void:
	if _look.look != null:
		_look.look.lean = angle


## Holds [param clip] from second [param at] on instead of standing and walking: a seat in a pub,
## a dance floor. [method set_sitting] with false lets go.
func hold(clip: StringName, at := 0.0) -> void:
	if _player == null or not _player.has_animation(clip):
		return
	_sitting = true
	_moving = false
	_water = &""
	_player.speed_scale = 1.0
	_player.play(clip, FADE)
	_player.seek(at)


## Lies still on a bed: the calm standing clip, turned by whoever places the body.
func rest() -> void:
	if not _sitting or _player != null and _player.current_animation != String(IDLE):
		hold(IDLE)


## Whether the figure sits (and may not jump or walk off with a gesture).
func is_sitting() -> bool:
	return _sitting


## Take-off: the jump clip plays until [method land].
func jump() -> void:
	if _player == null or _sitting:
		return
	_airborne = true
	_water = &""
	_break_gesture()
	_idle_timer = 8.0
	_player.speed_scale = 1.0
	if _player.has_animation(JUMP):
		_player.play(JUMP, 0.1)


## Back on the ground: walking or standing takes over again.
func land() -> void:
	if not _airborne:
		return
	_airborne = false
	_moving = false
	if _player != null:
		_player.play(IDLE, FADE)


## Moves at [param speed] m/s (negative = backwards); 0 makes the figure stand again.
func move(speed: float) -> void:
	if _player == null or _sitting or _airborne or _water != &"":
		return
	if absf(speed) < STILL:
		if _moving:
			_moving = false
			_player.speed_scale = 1.0
			_player.play(IDLE, FADE)
		return
	_moving = true
	_break_gesture()
	var clip := gait(speed)
	if _player.current_animation != clip:
		_player.play(clip, FADE)
	_player.speed_scale = speed / (RUN_PACE if clip == RUN else WALK_PACE)


## Shows the water clip [param clip] at playback speed [param pace]; empty gives standing and
## walking back.
func swim(clip: StringName, pace: float, fade := FADE) -> void:
	if _player == null or _sitting or _airborne or (clip == &"" and _water == &""):
		return
	_player.speed_scale = pace
	if clip == _water or (clip != &"" and not _player.has_animation(clip)):
		return
	_water = clip
	_moving = false
	_break_gesture()
	_player.play(clip if clip != &"" else StringName(IDLE), fade)


## Water clip shown now; empty = on land.
func water_clip() -> StringName:
	return _water


## How far the water clip has played, 0..1; 0 without one.
func water_time() -> float:
	if _player == null or _water == &"" or _player.current_animation != String(_water):
		return 0.0
	return _player.current_animation_position / maxf(_player.current_animation_length, 0.01)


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
	_look.start()
	if float(r["hold"]) > 0.0:
		_look.to(look[0], look[1], look[2], 0.0, 0.0, 0.35)
		_look.hold(float(r["hold"]))
		_look.straight(0.4)
	_look.then(_play_clip.bind(str(r["clip"])))


## Hair/head: turn to one side, tilt the head as if in front of a mirror, then turn to the other side.
func _mirror_moment() -> void:
	_face.flash("cool", 2.4)
	_look.start()
	_look.to(0.0, 0.0, -0.1, 0.25, 0.5, 0.35)
	_look.hold(0.5)
	_look.to(0.0, 0.0, -0.1, -0.25, -0.5, 0.45)
	_look.hold(0.5)
	_look.straight(0.4)
	_look.then(_face.flash.bind("zwinkern", 0.5))


func _process(delta: float) -> void:
	if _player == null:
		return
	var still := not (_moving or _sitting or _airborne or _water != &"")
	_stood = _stood + delta if still else 0.0
	_idle_timer -= delta
	if _idle_timer <= 0.0 and still and not _gesturing and _player.current_animation == IDLE:
		_idle_timer = _rng.randf_range(5.0, 9.0)
		var ctx: Dictionary = context.call() if context.is_valid() else {}
		gesture(IdleGestures.pick(ctx, _stood, _last_gesture, _rng))


## Plays gesture [param g] (a row of [IdleGestures]): clip, face, look steps and shivering.
func gesture(g: Dictionary) -> void:
	if g.is_empty() or _sitting or _airborne or _moving:
		return
	_last_gesture = str(g.get("id", ""))
	_gesturing = true
	_idle_timer = maxf(_idle_timer, 4.0)
	if not str(g.get("gesicht", "")).is_empty() and _face != null:
		_face.flash(str(g["gesicht"]), 2.0)
	_play_clip(str(g.get("clip", "")))
	var shivers := float(g.get("zittern", 0.0))
	var looks: Array = g.get("blick", [])
	_look.shiver(shivers > 0.0)
	_look.start()
	_look.steps(looks)
	_look.hold(maxf(0.05, shivers - LookMoves.length(looks)))
	_look.then(_end_gesture)


## The id of the gesture playing now ("" when none).
func current_gesture() -> String:
	return _last_gesture if _gesturing else ""


func _end_gesture() -> void:
	_gesturing = false
	_look.shiver(false)


## Walking off cuts a gesture short: the look goes back to straight ahead.
func _break_gesture() -> void:
	if not _gesturing:
		return
	_end_gesture()
	_look.start()
	_look.straight(0.2)


func _play_clip(clip: String) -> void:
	if clip == "" or _water != &"" or not _player.has_animation(clip):
		return
	_player.play(clip, FADE)


func _on_finished(_name: StringName) -> void:
	# Sitting and water clips play once and must hold their last frame.
	if _sitting or _water != &"":
		return
	_player.play(IDLE, FADE)
