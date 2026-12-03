class_name InputHint
extends Node
## Tastenhinweis, der dem zuletzt benutzten Gerät folgt: Kind eines [Label]s, hält den
## Text für Tastatur/Maus und den für das Gamepad.

## Ab diesem Ausschlag zählt ein Stick oder Trigger als benutzt.
const STICK := 0.5
## Ab dieser Strecke zählt eine Mausbewegung (Zittern wechselt nicht zurück).
const MOUSE := 4.0
## So viele Mausbewegungen braucht es: Beim Freigeben des Zeigers springt er einmal.
const MOTIONS := 3

## true, wenn zuletzt das Gamepad benutzt wurde.
static var pad_active := false

static var _motions := 0
static var _last_motion: InputEvent

var _keys := ""
var _pad := ""


## Hängt den Hinweis an [param label] oder ändert dort die Texte.
static func attach(label: Label, keys_text: String, pad_text: String) -> void:
	var hint := label.get_node_or_null("InputHint") as InputHint
	if hint == null:
		hint = InputHint.new()
		hint.name = "InputHint"
		label.add_child(hint)
	hint._keys = keys_text
	hint._pad = pad_text
	hint._show()


## Gerät zum Ereignis: true Gamepad, false Tastatur/Maus, null sagt nichts aus.
static func device_of(event: InputEvent) -> Variant:
	if event is InputEventJoypadButton:
		_motions = 0
		return true
	var axis := event as InputEventJoypadMotion
	if axis != null:
		if absf(axis.axis_value) < STICK:
			return null
		_motions = 0
		return true
	if event is InputEventKey or event is InputEventMouseButton:
		return false
	var motion := event as InputEventMouseMotion
	if motion == null or motion.relative.length() < MOUSE:
		return null
	if motion != _last_motion:  # jeder Hinweis sieht dasselbe Ereignis
		_last_motion = motion
		_motions += 1
	return false if _motions >= MOTIONS else null


func _init() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


func _input(event: InputEvent) -> void:
	var pad: Variant = device_of(event)
	if pad != null:
		pad_active = pad
		_show()


func _show() -> void:
	var label := get_parent() as Label
	var text := _pad if pad_active else _keys
	if label != null and label.text != text:
		label.text = text
