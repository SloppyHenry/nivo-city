class_name SwimMotion
extends RefCounted
## Picks the water clip ([SwimClips]) of a figure from its posture, speed and depth: wading,
## crawling, treading water, diving, the ways down and up between them and pulling up an edge.
## With lamp or scooter in the hands ([member AvatarMotion.water_tool]) their own clips.
## Used by the own figure and by the other players' figures.

## Speeds (m/s) the clips match at playback speed 1.
const CRAWL_PACE := 1.2
const DIVE_PACE := 1.0
const WADE_PACE := 0.8
## Slowest and fastest playback of the loops.
const PACE_MIN := 0.6
const PACE_MAX := 2.2
## The figure crawls from this speed (m/s) and treads water below the lower one.
const CRAWL_FROM := 0.3
const TREAD_BELOW := 0.15
## Deeper than this (m) walking becomes wading.
const WADE_FROM := 0.4
const FADE := 0.25
const DIVING := AvatarSwim.Posture.DIVE
## Quick fade into a way down or up, or onto an edge.
const FADE_ONCE := 0.12
## Lengths of the clips that play once (s).
const LENGTHS := {SwimClips.DOWN: 1.1, SwimClips.UP: 1.2, SwimClips.CLIMB: AvatarSwim.CLIMB_TIME}

## Clip of the last step; empty = standing and walking as on land.
var clip := &""

var _posture: int = AvatarSwim.Posture.DRY
var _climbing := false
var _tool := ""
## Went under feet first: treads water up to the surface instead of swimming off.
var _feet_first := false
## Seconds left of a clip that plays once.
var _left := 0.0


## One frame of a figure in [param posture] ([enum AvatarSwim.Posture]) swimming or walking at
## [param speed] m/s in water of [param depth] m; [param climbing] = pulling up an edge.
func update(
	motion: AvatarMotion, posture: int, speed: float, depth: float, climbing: bool, delta: float
) -> void:
	_left = maxf(_left - delta, 0.0)
	_tool = motion.water_tool if motion != null else ""
	var before := clip
	var ended := LENGTHS.has(before) and _left == 0.0
	clip = _next(posture, speed, depth, climbing)
	_posture = posture
	_climbing = climbing
	if clip != before and LENGTHS.has(clip):
		_left = float(LENGTHS[clip])
	if motion != null:
		motion.swim(clip, pace(clip, speed), _fade(before, ended))


## Playback speed of [param of] at [param speed] m/s.
static func pace(of: StringName, speed: float) -> float:
	match of:
		SwimClips.CRAWL:
			return clampf(speed / CRAWL_PACE, PACE_MIN, PACE_MAX)
		SwimClips.DIVE, SwimClips.LAMP_DIVE:
			return clampf(speed / DIVE_PACE, PACE_MIN, PACE_MAX)
		SwimClips.WADE:
			return clampf(speed / WADE_PACE, PACE_MIN, PACE_MAX)
		_:
			return 1.0


func _next(posture: int, speed: float, depth: float, climbing: bool) -> StringName:
	if climbing and not _climbing:
		return SwimClips.CLIMB
	if _left > 0.0 and _goes_on(posture):
		return clip
	_feet_first = posture == DIVING and (_feet_first or _posture == AvatarSwim.Posture.FALL)
	var next := &""
	match posture:
		AvatarSwim.Posture.FALL:
			next = SwimClips.FALL
		AvatarSwim.Posture.HEADER:
			next = SwimClips.HEADER
		AvatarSwim.Posture.SWIM:
			next = _at_surface(speed)
		AvatarSwim.Posture.DIVE:
			next = SwimClips.TREAD if _feet_first else _under()
		AvatarSwim.Posture.WADE:
			if depth > WADE_FROM and speed > AvatarMotion.STILL:
				next = SwimClips.WADE
	return next


## Diving; pulled by the scooter both hands stay on its grips, also on the way down and up.
func _under() -> StringName:
	if _tool == DiveGear.SCOOTER:
		return SwimClips.SCOOTER_DIVE
	if _posture == AvatarSwim.Posture.SWIM:
		return SwimClips.DOWN
	return SwimClips.LAMP_DIVE if _tool == DiveGear.LAMP else SwimClips.DIVE


func _at_surface(speed: float) -> StringName:
	if _tool == DiveGear.SCOOTER:
		var least := TREAD_BELOW if clip == SwimClips.SCOOTER_SURFACE else CRAWL_FROM
		return SwimClips.SCOOTER_SURFACE if speed > least else SwimClips.SCOOTER_IDLE
	if _posture == DIVING and clip != SwimClips.TREAD:
		return SwimClips.UP
	var from := TREAD_BELOW if clip == SwimClips.CRAWL else CRAWL_FROM
	return SwimClips.CRAWL if speed > from else SwimClips.TREAD


## Whether the clip playing once still fits [param posture]: pulling up always ends.
func _goes_on(posture: int) -> bool:
	match clip:
		SwimClips.CLIMB:
			return true
		SwimClips.DOWN:
			return posture == AvatarSwim.Posture.DIVE
		SwimClips.UP:
			return posture == AvatarSwim.Posture.SWIM
	return false


## The ways down and up end exactly in the first frame of their loop: no fade there.
func _fade(before: StringName, ended: bool) -> float:
	if LENGTHS.has(clip):
		return FADE_ONCE
	if ended and before == SwimClips.DOWN and clip == SwimClips.DIVE:
		return 0.0
	if ended and before == SwimClips.UP and clip == SwimClips.CRAWL:
		return 0.0
	return FADE
