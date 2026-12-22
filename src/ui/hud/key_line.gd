class_name KeyLine
extends Control
## One line of hints with key caps ([KeyCap]) for status bars: takes "Klick: setzen · R: drehen",
## an optional warning comes first in red. Clips instead of widening the bar.

const SIZE := 6
const GAP := 7
## Longer keys than elsewhere: mouse gestures like "Umschalt+Klick".
const KEY_LIMIT := 40

var _shown := ""


func _init() -> void:
	name = "Tasten"
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_FILL


## Shows [param text]; rebuilt only when something changed.
func show_text(text: String, warn := "") -> void:
	var want := warn + "\n" + text
	if want == _shown:
		return
	_shown = want
	for old: Node in get_children():
		remove_child(old)
		old.queue_free()
	var row := KeyCap.row(text, SIZE, GAP, KEY_LIMIT)
	row.alignment = BoxContainer.ALIGNMENT_BEGIN
	if not warn.is_empty():
		var label := HudParts.label(NeonPalette.SIGNAL_RED, SIZE, false, true)
		label.text = warn
		row.add_child(label)
		row.move_child(label, 0)
	add_child(row)
	row.set_anchors_and_offsets_preset(Control.PRESET_LEFT_WIDE)
