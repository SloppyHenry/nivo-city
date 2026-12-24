class_name StagePlay
extends Node
## Working at a desk: as long as the player stands at one ([NightUse]) the card ([StageCard])
## shows its controls, for mouse, keyboard and pad. Presses go to the server at once, sliders a
## few times a second.

## Pause between two changes sent (s); [constant StageDesk.MOST_A_SECOND] lets them all through.
const SEND_S := 0.12
## Pause between two presses (s): the light switches less than three times a second, so the
## server refuses faster ones (SWITCH_MS in console.rs).
const PRESS_S := 0.45
## Presses waiting at most; more are forgotten.
const QUEUE := 4
## The view over the hall: this far above and in front of the feet at the desk (m), looking
## down so that the hall lies above the card (degrees).
const EYE := Vector2(2.3, 0.9)
const DOWN := 13.0
const FOV := 78.0

var link: StageLink
var use: NightUse
var show: LightShow
var card := StageCard.new()
var _view := Camera3D.new()
var _desk: Dictionary = {}
## Slider values not sent yet, and presses: [wish, position heard when pressing].
var _wish: Dictionary = {}
var _presses: Array[Array] = []
var _until := 0.0
var _until_press := 0.0


func _ready() -> void:
	_view.fov = FOV
	use.life.add_child(_view)
	card.changed.connect(_change)
	card.automatic.connect(_automatic)


func is_open() -> bool:
	return not _desk.is_empty()


func _process(delta: float) -> void:
	var now := use.own_stand()
	if now.is_empty() or StageDesk.reach(str(now["art"])) == 0:
		now = {}
	if now != _desk:
		_desk = now
		_wish = {}
		_presses.clear()
		if is_open():
			var lift := show._rig != null and show._rig.can_lower()
			card.open(StageDesk.reach(str(_desk["art"])), lift)
			_look()
		else:
			card.close()
			_look_back()
	if not is_open():
		return
	_until -= delta
	_until_press -= delta
	_send_next()
	card.show_state(link.desk(_desk["haus"], _desk["platz"]))
	card.show_scene(show.scene)


## From the desk into the hall.
func _look() -> void:
	var venue := use.venues.venue(_desk["haus"])
	var i: int = _desk["platz"]
	var turn := Basis(Vector3.UP, venue.yaw(i) + PI)
	_view.global_transform = Transform3D(
		turn * Basis(Vector3.RIGHT, -deg_to_rad(DOWN)),
		venue.spot(i) + Vector3.UP * EYE.x + turn * Vector3.FORWARD * EYE.y
	)
	_view.make_current()


func _look_back() -> void:
	if _view.current and use.modes != null and use.modes.avatar != null:
		use.modes.avatar.camera.make_current()


func _input(event: InputEvent) -> void:
	if not is_open() or get_tree().paused or get_viewport().gui_get_focus_owner() is LineEdit:
		return
	if _take_key(event as InputEventKey) or _take_button(event as InputEventJoypadButton):
		get_viewport().set_input_as_handled()


func _take_key(key: InputEventKey) -> bool:
	if key == null or not key.pressed or key.echo:
		return false
	if key.ctrl_pressed or key.meta_pressed or key.alt_pressed:
		return false
	var code := key.physical_keycode
	var light := card.can(StageLink.LIGHT)
	if light and code >= KEY_1 and code < KEY_1 + StageCard.SCENES.size():
		card.pick_scene(code - KEY_1)
	elif light and code == KEY_SPACE:
		_change("licht", "strobo", true)
	elif light and code == KEY_B:
		card.toggle_dark()
	elif code == KEY_R:
		_automatic()
	elif code == KEY_F:
		use.escape_close()
	else:
		return false
	return true


func _take_button(button: InputEventJoypadButton) -> bool:
	if button == null or not button.pressed:
		return false
	if button.button_index == JOY_BUTTON_BACK:
		_automatic()
		return true
	if not card.can(StageLink.LIGHT):
		return false
	match button.button_index:
		JOY_BUTTON_X:
			_change("licht", "strobo", true)
		JOY_BUTTON_Y:
			card.toggle_dark()
		JOY_BUTTON_LEFT_SHOULDER, JOY_BUTTON_RIGHT_SHOULDER:
			var step := 1 if button.button_index == JOY_BUTTON_RIGHT_SHOULDER else -1
			card.pick_scene(posmod(card.scene_index() + step, StageCard.SCENES.size()))
		_:
			return false
	return true


## [param part] is "licht" or "ton".
func _change(part: String, key: String, value: Variant) -> void:
	if value is float:
		if not _wish.has(part):
			_wish[part] = {}
		_wish[part][key] = value
	else:
		_press({part: {key: value}})


func _automatic() -> void:
	_wish = {}
	card.forget()
	_press({"auto": true})


## Presses go out one by one in their order, each with the beat it was meant for.
func _press(wish: Dictionary) -> void:
	if _presses.size() < QUEUE:
		_presses.append([wish, show.heard.call(show._title)])
	_send_next()


func _send_next() -> void:
	if _until > 0.0:
		return
	if not _presses.is_empty() and _until_press <= 0.0:
		_until_press = PRESS_S
		var press: Array = _presses.pop_front()
		_send(press[0], press[1])
	elif not _wish.is_empty():
		_send(_wish, show.heard.call(show._title))
		_wish = {}


func _send(wish: Dictionary, heard: int) -> void:
	_until = SEND_S
	var desk := _desk
	use.client.request(
		func(id: int, me: String) -> Dictionary:
			return StageMessage.change(id, me, desk, wish, heard)
	)


## The server's refusal, shown on the card.
func refuse(code: String, text: String) -> void:
	if code == StageDesk.ERR_DESK and is_open():
		card.forget()
		card.say(text)
