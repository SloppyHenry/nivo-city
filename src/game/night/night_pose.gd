class_name NightPose
extends RefCounted
## A player's figure ([Avatar]) at a stand of a pub or club, or with a drink in the hand:
## the clip, the part in the hand and the place, the same for the own figure and others.

const DRINK := "trinken"

var body: Avatar
var venue: NightVenues.Venue
## Stand in [member venue]; -1 = only drinking where the figure is.
var stand := -1
## Server second at which a drink is finished.
var until := INF
var _clip := ""
var _on: AnimationPlayer
var _hands := NightHands.new()


## Shows what the figure does at server second [param seconds].
func update(seconds: float) -> void:
	if not is_instance_valid(body) or body.player == null:
		return
	var clip := DRINK
	var since := float(NightHands.entry(DRINK).get("dauer_s", 3.0)) - (until - seconds)
	if stand >= 0:
		var act := venue.act(stand, seconds)
		if act.size() < 2:
			return
		clip = NightVenues.clip_name(int(act[0]))
		since = act[1]
		_pin()
	if clip != _clip or _on != body.player:
		_start(clip, maxf(since, 0.0))
	_hands.at(body.player.current_animation_position)


## The figure stands freely again.
func release() -> void:
	_hands.show_clip(null, "")
	if is_instance_valid(body):
		body.transform = Transform3D.IDENTITY
		body.motion.set_sitting(false)


func _start(clip: String, since: float) -> void:
	_clip = clip
	_on = body.player
	var in_lib := NightClips.ensure(_on, clip)
	if in_lib == &"":
		return
	var length := _on.get_animation(in_lib).length
	body.motion.hold(in_lib, fmod(since, length) if clip.ends_with("-loop") else since)
	_hands.show_clip(body.skeleton, clip)


## The body is exactly at the stand, wherever walls push the player's own position.
func _pin() -> void:
	var size := body.global_basis.get_scale()
	var turn := Basis(Vector3.UP, venue.yaw(stand)).scaled(size)
	body.global_transform = Transform3D(turn, venue.spot(stand))
