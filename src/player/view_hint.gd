class_name ViewHint
extends RefCounted
## Third and first person on foot: zooming in switches only after a clear push of its own, and
## the switch says how to get back.

## A pause this long (ms) starts a new movement of the hand; what runs on from a swipe does not.
const PAUSE_MS := 250
## Wheel notches past the closest distance until first person.
const PUSHES := 1.5
const SHOWN_S := 3.0

var _last := -PAUSE_MS
var _push := 0.0
var _armed := false


## The wheel or trackpad moved by [param steps] (negative in) at [param now] (ms).
func zoom(avatar: AvatarController, steps: float, now: int) -> void:
	var camera := avatar.camera
	if steps > 0.0 or camera.first_person:
		_armed = false
		_push = 0.0
		if steps > 0.0 and camera.first_person:
			avatar.set_first_person(false)
		elif steps > 0.0:
			camera.zoom(steps)
		return
	if camera.distance > OrbitCamera.DIST_MIN:
		camera.zoom(steps)
		_armed = false
		_push = 0.0
	else:
		_armed = _armed or now - _last >= PAUSE_MS
		if _armed:
			_push -= steps
		if _push >= PUSHES:
			_armed = false
			_push = 0.0
			avatar.set_first_person(true)
	_last = now


## Keeps the choice for the next figure of [param modes] and names the way back.
static func wire(avatar: AvatarController, modes: PlayerModeSwitch) -> void:
	var layer := CanvasLayer.new()
	var note := HudToast.new("SichtHinweis")
	layer.add_child(note)
	avatar.add_child(layer)
	avatar.perspective_changed.connect(
		func(on: bool) -> void:
			modes.first_person = on
			if on:
				note.say_keys("Ich-Sicht · V: zurück", SHOWN_S)
			else:
				note.dismiss()
	)
