class_name PlayerStrike
extends Node
## Shoving and punching people on foot: left mouse button / R2 punches, right mouse button /
## L2 shoves. Rust decides who is hit and whether they stagger or go down
## (`crowd_fight`: K.O. for a while, nobody dies); here only input, arm movement and rumble.
## A guest's figure moves its arms, the people belong to the host.

const SHOVE := 0
const PUNCH := 1
const ACTIONS := {&"avatar_punch": PUNCH, &"avatar_shove": SHOVE}
## Results of the simulation.
const MISSED := 0
const KNOCKED_OUT := 2
## Pause between two blows (s) and the moment the arm is out.
const PAUSE := 0.5
const HIT_AFTER := 0.12

## Result of the last blow.
var last := MISSED
var _modes: PlayerModeSwitch
var _city: CityLife
var _impact: CarImpact
var _pose: StrikePose
var _wait := 0.0
var _due := 0.0
var _kind := PUNCH
## Triggers held down (action -> bool) and whether the current event is a new press.
var _held := {}
var _fresh := true


func _init(modes: PlayerModeSwitch, city: CityLife, impact: CarImpact) -> void:
	name = "PlayerStrike"
	_modes = modes
	_city = city
	_impact = impact


## Every step of a held trigger is an event of its own: only the press itself may strike, so
## neither a held trigger nor the throttle while getting out of the car does.
func _input(event: InputEvent) -> void:
	_fresh = true
	if not event is InputEventJoypadMotion:
		return
	for action: StringName in ACTIONS:
		if event.is_action(action):
			var down := event.is_action_pressed(action)
			_fresh = down and not _held.get(action, false)
			_held[action] = down


func _unhandled_input(event: InputEvent) -> void:
	if not _fresh or MouseCapture.blocked(get_tree()):
		return
	for action: StringName in ACTIONS:
		if event.is_action_pressed(action) and start(ACTIONS[action]):
			get_viewport().set_input_as_handled()


## Whether the player can strike now: on foot outdoors, not sitting, no shop or workshop open
## (they take the figure's input away) and not in the build mode (the mode switch rests).
func ready_to_strike() -> bool:
	var av := _modes.avatar
	if av == null or av.body == null or _modes.indoors:
		return false
	if _modes.process_mode == Node.PROCESS_MODE_DISABLED:
		return false
	return av.is_processing_unhandled_input() and not av.body.motion.is_sitting()


## Begins a blow; false if not possible or still busy with the last one.
func start(kind: int) -> bool:
	if _wait > 0.0 or not ready_to_strike():
		return false
	var av := _modes.avatar
	_kind = kind
	_wait = PAUSE
	_due = HIT_AFTER
	_arms(av).start(kind == PUNCH)
	return true


func _physics_process(delta: float) -> void:
	_wait = maxf(_wait - delta, 0.0)
	if _due <= 0.0:
		return
	_due -= delta
	if _due <= 0.0:
		_land()


func _land() -> void:
	last = MISSED
	var av := _modes.avatar
	if av == null or _impact == null or not _impact.people_live():
		return
	var crowd: Object = _city.citizens.crowd
	CarImpact.hand_walls(_city, crowd)
	last = crowd.call(&"strike", Vector2(av.position.x, av.position.z), av.forward(), _kind)
	if last != MISSED:
		var hard := 0.7 if last == KNOCKED_OUT else 0.35
		PadRumble.pulse(hard * 0.6, hard, 0.15)


## The arm movement on the current skeleton of the figure (it changes with the clothes).
func _arms(av: AvatarController) -> StrikePose:
	var sk := av.body.skeleton
	if not is_instance_valid(_pose) or _pose.get_parent() != sk:
		_pose = StrikePose.new()
		sk.add_child(_pose)
	return _pose
