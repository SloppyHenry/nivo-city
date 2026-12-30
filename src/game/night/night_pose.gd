class_name NightPose
extends RefCounted
## A player's figure ([Avatar]) at a stand of a pub or club, or with a drink in the hand:
## the clip, the part in the hand and the place, the same for the own figure and others.

const DRINK := "trinken"
const PLAY_KEYS := "keyboard_spielen-loop"
## Drinking on a bar stool; other seats go on with their own clip.
const STOOL := "barhocker"
const STOOL_DRINK := "barhocker_trinken"

var body: Avatar
var venue: NightVenues.Venue
## Stand in [member venue]; -1 = only drinking where the figure is.
var stand := -1
## Server second at which a figure that only drinks is done.
var until := INF
## What was ordered last, and the server second at which it is finished.
var ware := ""
var sip_until := 0.0
## Plays the organ or piano it sits at right now.
var playing := false
var _clip := ""
## Another order while the clip still runs.
var _again := false
var _on: AnimationPlayer
var _hands := NightHands.new()


## Shows what the figure does at server second [param seconds].
func update(seconds: float) -> void:
	if not is_instance_valid(body) or body.player == null:
		return
	var clip := DRINK
	var since := length_of(DRINK) - (until - seconds)
	if stand >= 0 and venue.on_cushion(stand):
		_rest()
		return
	if stand >= 0:
		var act := venue.act(stand, seconds)
		if act.size() < 2:
			return
		clip = NightVenues.clip_name(int(act[0]))
		since = act[1]
		if seconds < sip_until and str(venue.stands[stand]["art"]) == STOOL:
			clip = STOOL_DRINK
			since = length_of(clip) - (sip_until - seconds)
	if clip != _clip or _on != body.player or _again:
		_start(clip, maxf(since, 0.0))
	if stand >= 0:
		_pin(clip)
	_hands.at(body.player.current_animation_position)


## Drinks or eats [param what] from server second [param now] on.
func sip(what: String, now: float) -> void:
	ware = what
	_again = true
	if stand >= 0:
		sip_until = now + length_of(STOOL_DRINK)
	else:
		until = now + length_of(DRINK)


## Seconds [param clip] takes.
static func length_of(clip: String) -> float:
	return float(NightHands.entry(clip).get("dauer_s", 3.0))


## The figure stands freely again.
func release() -> void:
	_hands.show_clip(null, "")
	if is_instance_valid(body):
		body.transform = Transform3D.IDENTITY
		body.motion.set_sitting(false)


func _start(clip: String, since: float) -> void:
	_clip = clip
	_again = false
	_on = body.player
	var in_lib := NightClips.ensure(_on, clip)
	if in_lib == &"":
		return
	var length := _on.get_animation(in_lib).length
	body.motion.hold(in_lib, fmod(since, length) if clip.ends_with("-loop") else since)
	_hands.show_clip(body.skeleton, clip, ware if clip in [DRINK, STOOL_DRINK] else "")


## On a chair or bed of an ordinary house: like on the furniture at home ([HomeUseLook]).
func _rest() -> void:
	_pin()
	if playing:
		if _clip != PLAY_KEYS or _on != body.player:
			_start(PLAY_KEYS, 0.0)
		var to_seat := SitFit.shift(body, NightClips.library_name(PLAY_KEYS))
		body.global_transform *= Transform3D(Basis(), to_seat)
		return
	if _clip == PLAY_KEYS:
		_clip = ""
		body.motion.set_sitting(false)
	if str(venue.stands[stand]["art"]) == BuildingPlaces.RECLINED:
		if _clip != BuildingPlaces.RECLINE_CLIP or _on != body.player:
			_start(BuildingPlaces.RECLINE_CLIP, 0.0)
	elif str(venue.stands[stand]["art"]) == BuildingPlaces.SEAT:
		body.motion.set_sitting(true)
	else:
		body.motion.rest()


## The body is exactly at the stand, wherever walls push the player's own position.
func _pin(clip := "") -> void:
	var lib_clip := NightClips.library_name(clip) if not clip.is_empty() else &""
	body.global_transform = venue.place(stand, body, lib_clip)
