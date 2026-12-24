class_name LightShow
extends Node3D
## Runs the light show of the nearest open club with lamps ([LightRig]) while its room is
## loaded and the camera is close. Follows the club's own programme ([MusicRules]), so all
## players see the same at the same time, whatever they listen to themselves.

## Up to here (m) from the lamps the show runs; seen through door and windows from outside.
const REACH := 24.0
const TICK_S := 0.5
## Off from the music heard by more than this (ms), the light moves over to it.
const SLACK_MS := 40

var life: NightLife
var client: GameClient
## Position (ms) at which this PC hears a track, -1 if it doesn't ([method RadioPlayer.heard_ms]):
## players start the same programme some 100 ms apart, but the light must hit the beat.
var heard: Callable = func(_title: String) -> int: return -1
## What a desk sets in the house (JSON for [method LightRig.set_desk]), "" = automatic.
var desk: Callable = func(_house: String) -> String: return ""
## Scene shown now, "" without a show.
var scene := ""
var _rig: LightRig
var _venue: NightVenues.Venue
## Houses without lamps.
var _bare: Dictionary[String, bool] = {}
var _idle: Dictionary = {}
var _title := ""
var _wish := ""
## Position in the track (ms) minus the local clock.
var _offset := 0
var _until := 0.0


func _ready() -> void:
	_idle = MusicRules.sanitize({})


func _process(delta: float) -> void:
	_until -= delta
	if _until <= 0.0:
		_until = TICK_S
		_choose()
	if _rig == null:
		return
	var wish: String = desk.call(_venue.id)
	if wish != _wish:
		_wish = wish
		_rig.set_desk(wish)
	var gentle := Settings.data.display.reduce_flashing
	var quality := Settings.data.graphics.light_quality
	scene = _rig.show_moment(_title, Time.get_ticks_msec() + _offset, gentle, quality)


func _choose() -> void:
	var cam := get_viewport().get_camera_3d()
	var next := _nearest(cam.global_position) if cam != null else null
	if next != _venue:
		_drop()
		if next != null:
			_rig = LightRig.of(next.model, hash(next.id))
			if _rig == null:
				_bare[next.model] = true
				return
			_venue = next
			_rig.transform = next.xf
			add_child(_rig)
	if _venue != null:
		_tune()


func _nearest(eye: Vector3) -> NightVenues.Venue:
	var best: NightVenues.Venue = null
	var best_d := INF
	var rooms := life.open_rooms()
	for v: NightVenues.Venue in life.venues.list:
		var d := v.at.distance_to(Vector2(eye.x, eye.z))
		if d > REACH + v.reach or d >= best_d or _bare.has(v.model) or not rooms.has(v.id):
			continue
		best_d = d
		best = v
	return best


## Looks up what the club plays; the clock is the server's.
func _tune() -> void:
	_title = ""
	if _venue.open(life.hours.call()) <= 0.0:
		return
	var now := MusicRules.server_ms(client.state.music)
	var programme: Dictionary = MusicRules.view(_idle, now, _venue.id).get("hintergrund", {})
	_title = str((programme.get("laeuft", {}) as Dictionary).get("id", ""))
	var offset := int(programme.get("position_ms", 0)) - Time.get_ticks_msec()
	var ear: int = heard.call(_title)
	if ear >= 0:
		offset = ear - Time.get_ticks_msec()
	if absi(offset - _offset) > SLACK_MS:
		_offset = offset


func _drop() -> void:
	if _rig != null:
		_rig.queue_free()
	_rig = null
	_venue = null
	_wish = ""
	scene = ""
