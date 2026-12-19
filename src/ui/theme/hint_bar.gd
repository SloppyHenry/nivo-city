class_name HintBar
extends HBoxContainer
## Reusable amber [KeyCap] control overlay bar for menus, settings, HUD windows, shops and editors.
## Automatically switches between keyboard/mouse and gamepad glyphs ([PadMode], [PadBinds]).

var _keys: Array = []
var _pad: Array = []
var _font_size := 6
var _gap := 8
var _shown_pad := -1
var _shown_binds := -1
var _shown_text := ""


func _init(font_size: int = 6, gap: int = 8) -> void:
	name = "HintBar"
	_font_size = font_size
	_gap = gap
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_constant_override("separation", gap)


## Sets `[key, verb]` pairs for keyboard/mouse and optional [param pad_pairs] (Xbox names).
func set_hints(keys_pairs: Array, pad_pairs: Array = []) -> void:
	_keys = keys_pairs
	_pad = pad_pairs if not pad_pairs.is_empty() else keys_pairs
	_shown_pad = -1
	_rebuild()


## Sets raw hint texts ("Klick: wählen · R: drehen") for keyboard and gamepad.
func set_text_hints(keys_text: String, pad_text: String = "") -> void:
	var pad := pad_text if not pad_text.is_empty() else keys_text
	set_hints(KeyCap.split(keys_text), KeyCap.split(pad))


func _process(_delta: float) -> void:
	if not is_visible_in_tree():
		return
	var pad := int(PadMode.active())
	var binds := PadBinds.revision
	if pad != _shown_pad or binds != _shown_binds:
		_rebuild()


func _rebuild() -> void:
	_shown_pad = int(PadMode.active())
	_shown_binds = PadBinds.revision
	var src := _pad if _shown_pad == 1 else _keys
	var sig := _signature(src, _shown_pad == 1)
	if sig == _shown_text:
		return
	_shown_text = sig
	for c: Node in get_children():
		remove_child(c)
		c.queue_free()
	for entry: Variant in src:
		if not entry is Array or (entry as Array).size() < 2:
			continue
		var p := entry as Array
		var key_str := str(p[0])
		if _shown_pad == 1 and not key_str.is_empty():
			key_str = PadMode.text(key_str)
		var verb := str(p[1])
		var col := NeonPalette.UI_TEXT if key_str.is_empty() else NeonPalette.UI_TEXT_DIM
		add_child(KeyCap.entry(key_str, verb, _font_size, col))


static func _signature(src: Array, is_pad: bool) -> String:
	var parts: PackedStringArray = []
	for entry: Variant in src:
		if entry is Array and (entry as Array).size() >= 2:
			var k := str((entry as Array)[0])
			if is_pad and not k.is_empty():
				k = PadMode.text(k)
			parts.append("%s:%s" % [k, str((entry as Array)[1])])
	return "|".join(parts)
