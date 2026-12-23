class_name SwimHint
extends Node
## Key hints while the figure is in the water: swimming and diving keys, and the help to the
## shore when the figure is stuck. Back on dry land [signal dry_again] lets the world show the
## walking hints again.

signal dry_again

const SWIM: Array = [
	["WASD", "schwimmen"],
	["Shift", "schneller"],
	["Strg", "abtauchen"],
	["Leertaste", "auftauchen / hochziehen"],
	["V", "Ich/3. Person"],
]
const PAD_SWIM: Array = [
	["L-Stick", "schwimmen"],
	["L3", "schneller"],
	["R3", "abtauchen"],
	["A", "auftauchen / hochziehen"],
	["View", "Ich/3. Person"],
]
const WADE: Array = [["WASD", "waten"], ["Shift", "schneller"], ["Leertaste", "springen"]]
const PAD_WADE: Array = [["L-Stick", "waten"], ["L3", "schneller"], ["A", "springen"]]
const HELP: Array = [["Leertaste halten", "ans nächste Ufer"]]
const PAD_HELP: Array = [["A halten", "ans nächste Ufer"]]

var _modes: PlayerModeSwitch
var _label: Label
## Shown state: -1 dry, else [enum AvatarSwim.Posture] (+10 with the help).
var _shown := -1


func setup(modes: PlayerModeSwitch, label: Label) -> void:
	_modes = modes
	_label = label


func _process(_delta: float) -> void:
	var a := _modes.avatar if _modes != null else null
	var state := -1
	if a != null and a.swim.in_water():
		state = int(a.swim.posture) + (10 if a.swim.help_offered else 0)
	if state == _shown:
		return
	_shown = state
	if state < 0:
		dry_again.emit()
	elif state >= 10:
		InputHint.attach(_label, KeyCap.join(HELP), KeyCap.join(PAD_HELP))
	elif state == AvatarSwim.Posture.WADE:
		InputHint.attach(_label, KeyCap.join(WADE), KeyCap.join(PAD_WADE))
	else:
		InputHint.attach(_label, KeyCap.join(SWIM), KeyCap.join(PAD_SWIM))
