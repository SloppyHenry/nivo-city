class_name InputHint
extends Node
## Input hint that follows the last used device: child of a [Label], holds the
## text for keyboard/mouse and the one for the gamepad (written in Xbox names, shown in
## those of the pad in use, see [PadGlyphs]).

## From this deflection on, a stick or trigger counts as used.
const STICK := 0.5
## From this distance on, a mouse movement counts (jitter doesn't switch back).
const MOUSE := 4.0
## It takes this many mouse movements: the pointer jumps once when it is released.
const MOTIONS := 3

## true if the gamepad was used last.
static var pad_active := false

static var _motions := 0
static var _last_motion: InputEvent

var _keys := ""
var _pad := ""


## Attaches the hint to [param label] or changes the texts there.
static func attach(label: Label, keys_text: String, pad_text: String) -> void:
	var hint := label.get_node_or_null("InputHint") as InputHint
	if hint == null:
		hint = InputHint.new()
		hint.name = "InputHint"
		label.add_child(hint)
	hint._keys = keys_text
	hint._pad = pad_text
	hint._show()


## Device for the event: true gamepad, false keyboard/mouse, null tells nothing.
static func device_of(event: InputEvent) -> Variant:
	if event is InputEventJoypadButton:
		_motions = 0
		PadDevice.last_device = event.device
		return true
	var axis := event as InputEventJoypadMotion
	if axis != null:
		if absf(axis.axis_value) < STICK:
			return null
		_motions = 0
		PadDevice.last_device = axis.device
		return true
	if event is InputEventKey and event.device == PadDevice.SYNTH_DEVICE:
		return null  # a pad press standing in for a key (PadHud)
	if event is InputEventKey or event is InputEventMouseButton:
		return false
	var motion := event as InputEventMouseMotion
	if motion == null or motion.relative.length() < MOUSE:
		return null
	if motion != _last_motion:  # every hint sees the same event
		_last_motion = motion
		_motions += 1
	return false if _motions >= MOTIONS else null


func _init() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


func _ready() -> void:
	Settings.changed.connect(_on_settings_changed)


func _on_settings_changed(section: StringName) -> void:
	if section == &"controls":
		_show()


func _input(event: InputEvent) -> void:
	var pad: Variant = device_of(event)
	if pad != null:
		pad_active = pad
		_show()


func _show() -> void:
	var label := get_parent() as Label
	var text := PadMode.text(_pad) if PadMode.active() else _keys
	if label != null and label.text != text:
		label.text = text
