class_name InstrumentPlay
extends Node
## Playing the organ or the piano: as long as the player sits at one ([NightUse], places with
## `instrument` in [BuildingPlaces]) the keyboard, the pad and the mouse are its keys
## ([InstrumentKeys]). Organs have stops, and a few old pieces play by themselves. The others
## hear it ([InstrumentBand]). Standing up lets go of every key.

const CARD := preload("res://src/game/instruments/instrument_card.gd")
const OCTAVES := 2
## The pad's trigger counts as pressed from here on.
const TRIGGER := 0.4

var use: NightUse
var band: InstrumentBand
var card := CARD.new()
var stop := 0
var octave := 0
var _seat: Dictionary = {}
var _voice: InstrumentVoice
## What holds which keys: {key code, button or name: notes}.
var _down: Dictionary[Variant, PackedInt32Array] = {}
var _list: Array = []
var _piece := 0
## The running piece, its tones and how far it is (s); empty = none.
var _score := PackedFloat32Array()
var _at := 0.0


func _ready() -> void:
	name = "InstrumentSpiel"
	card.pressed.connect(_on_mouse)
	card.stop_chosen.connect(_choose_stop)
	card.piece_chosen.connect(_toggle_piece)


func is_open() -> bool:
	return not _seat.is_empty()


func _process(delta: float) -> void:
	var now := use.instrument_seat()
	if now != _seat:
		_close()
		if not now.is_empty() and InstrumentTones.available():
			_open(now)
	if not is_open():
		return
	_run_piece(delta)
	var notes := _notes()
	if notes != _voice.held():
		_voice.set_held(notes)
		card.show_held(notes)
		band.tell(notes, stop)
	band.playing(use.client.state.player_id, _voice.is_sounding())


func _notification(what: int) -> void:
	if what in [NOTIFICATION_PAUSED, NOTIFICATION_APPLICATION_FOCUS_OUT] and is_open():
		_silence()


func _open(seat: Dictionary) -> void:
	_seat = seat
	stop = 0
	octave = 0
	var kind := str(seat["instrument"])
	InstrumentTones.prepare(kind, stop)
	_voice = InstrumentVoice.make(kind)
	_voice.position = band.place_of(seat["haus"], int(seat["platz"]))
	band.add_child(_voice)
	_list = InstrumentTones.pieces(kind)
	_piece = 0
	card.open(kind, _list)


func _close() -> void:
	if not is_open():
		return
	_silence()
	band.fade_out(_voice)
	_voice = null
	_seat = {}
	card.close()


func _silence() -> void:
	_down.clear()
	_score = PackedFloat32Array()
	card.show_piece(-1)
	_voice.set_held(PackedInt32Array())
	card.show_held(PackedInt32Array())
	band.tell(PackedInt32Array(), stop)


## All keys held by fingers, buttons, mouse and the running piece, sorted.
func _notes() -> PackedInt32Array:
	var span := InstrumentTones.keys()
	var out := PackedInt32Array()
	for notes: PackedInt32Array in _down.values():
		for n: int in notes:
			if n >= span.x and n <= span.y and not out.has(n):
				out.append(n)
	for i: int in range(0, _score.size(), 3):
		if _score[i] <= _at and _score[i + 1] > _at and not out.has(int(_score[i + 2])):
			out.append(int(_score[i + 2]))
	out.sort()
	return out


func _input(event: InputEvent) -> void:
	if not is_open() or get_tree().paused or get_viewport().gui_get_focus_owner() is LineEdit:
		return
	if _take_key(event as InputEventKey) or _take_button(event as InputEventJoypadButton):
		get_viewport().set_input_as_handled()


func _take_key(key: InputEventKey) -> bool:
	if key == null or key.ctrl_pressed or key.meta_pressed or key.alt_pressed:
		return false
	var code := key.physical_keycode
	if not key.pressed:
		return _down.erase(code)
	var note := InstrumentKeys.note_of(code)
	if note >= 0:
		if not key.echo and not _down.has(code):
			_down[code] = PackedInt32Array([note + octave * 12])
		return true
	if key.echo:
		return false
	match code:
		KEY_UP, KEY_DOWN:
			_shift(1 if code == KEY_UP else -1)
		KEY_LEFT, KEY_RIGHT:
			_choose_piece(_piece + (1 if code == KEY_RIGHT else -1))
		KEY_TAB:
			_choose_stop(stop + 1)
		KEY_ENTER, KEY_KP_ENTER:
			_toggle_piece(_piece)
		KEY_F:
			use.escape_close()
		_:
			return false
	return true


func _take_button(button: InputEventJoypadButton) -> bool:
	if button == null:
		return false
	var id := "pad%d" % button.button_index
	if not button.pressed:
		return _down.erase(id)
	var pad := button.device
	if InstrumentKeys.PAD.has(button.button_index):
		var shift := octave * 12
		shift += int(Input.is_joy_button_pressed(pad, InstrumentKeys.PAD_SHARP))
		shift += 12 * int(Input.is_joy_button_pressed(pad, InstrumentKeys.PAD_OCTAVE))
		_down[id] = InstrumentKeys.pad_notes(
			InstrumentKeys.PAD[button.button_index],
			shift,
			Input.get_joy_axis(pad, JOY_AXIS_TRIGGER_LEFT) > TRIGGER,
			Input.get_joy_axis(pad, JOY_AXIS_TRIGGER_RIGHT) > TRIGGER
		)
		return true
	match button.button_index:
		JOY_BUTTON_BACK:
			_choose_stop(stop + 1)
		JOY_BUTTON_LEFT_STICK:
			_choose_piece(_piece + 1)
		JOY_BUTTON_RIGHT_STICK:
			_toggle_piece(_piece)
		InstrumentKeys.PAD_SHARP, InstrumentKeys.PAD_OCTAVE:
			pass
		_:
			return false
	return true


func _on_mouse(note: int) -> void:
	_down.erase("maus")
	if note >= 0:
		_down["maus"] = PackedInt32Array([note])


func _shift(by: int) -> void:
	octave = clampi(octave + by, -1, OCTAVES)
	card.show_octave(octave)


func _choose_stop(i: int) -> void:
	stop = posmod(i, InstrumentTones.stops(_voice.kind))
	InstrumentTones.prepare(_voice.kind, stop)
	_voice.set_stop(stop)
	card.show_stop(stop)
	band.tell(_voice.held(), stop)


func _choose_piece(i: int) -> void:
	_piece = posmod(i, maxi(_list.size(), 1))
	card.mark_piece(_piece)


## Starts piece [param i], or stops it if it is the one that plays.
func _toggle_piece(i: int) -> void:
	var stops := not _score.is_empty() and i == _piece
	_score = PackedFloat32Array()
	_choose_piece(i)
	if not stops and i < _list.size():
		_score = InstrumentTones.score(str(_list[i]["id"]))
		_at = -0.4
		if InstrumentTones.stops(_voice.kind) > 1:
			_choose_stop(int(_list[i]["register"]))
	card.show_piece(-1 if _score.is_empty() else i)


func _run_piece(delta: float) -> void:
	if _score.is_empty():
		return
	_at += delta
	if _at > _score[_score.size() - 2] + 1.0:
		_score = PackedFloat32Array()
		card.show_piece(-1)
