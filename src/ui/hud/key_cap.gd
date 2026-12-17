class_name KeyCap
extends RefCounted
## Key prompts as small glass key caps: the key in Plex Mono on a dark cap with a warm amber
## edge (lit like a window), the verb next to it in calm Plex Sans. Used by the control bar
## ([HudHint]) and the action prompt ([ActionPrompt]).

## Edge and key colour: the warm window light of the city.
const EDGE := NeonPalette.WINDOW_WARM
## Separator between entries in hint texts ("WASD: laufen · Q/E: drehen").
const SEP := " · "


## One hint entry: [key, verb] pairs → "key: verb · key: verb" (the format [InputHint] and
## [PadGlyphs] work on). A pair with an empty key is a plain message.
static func join(pairs: Array) -> String:
	var parts: PackedStringArray = []
	for p: Array in pairs:
		parts.append(p[1] if str(p[0]).is_empty() else "%s: %s" % [p[0], p[1]])
	return SEP.join(parts)


## Splits a hint text back into [key, verb] pairs; parts without "key: " become ["", text].
static func split(text: String) -> Array:
	var out: Array = []
	for part in text.split("·", false):
		var s := part.strip_edges()
		if s.is_empty():
			continue
		var colon := s.find(": ")
		if colon <= 0 or colon > 14:
			out.append(["", s])
		else:
			out.append([s.substr(0, colon), s.substr(colon + 2)])
	return out


## A key cap with [param key]; [param size] is the font size, [param edge] its rim colour.
static func cap(key: String, size := 7, edge := EDGE) -> PanelContainer:
	var out := PanelContainer.new()
	out.mouse_filter = Control.MOUSE_FILTER_IGNORE
	out.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	out.add_theme_stylebox_override("panel", cap_box(edge, size))
	var label := HudParts.label(NeonPalette.WINDOW_CREAM, size, false, true)
	label.text = key
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.custom_minimum_size = Vector2(size * 0.9, size * 1.5)
	out.add_child(label)
	return out


## Dark cap with a 1 px rim, a slightly brighter lower edge (the cap's "depth") and padding.
static func cap_box(edge: Color, size := 7) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = Color(NeonPalette.NIGHT_SKY.lerp(NeonPalette.CITY_FOG, 0.5), 0.9)
	box.border_color = Color(edge, 0.75)
	box.set_border_width_all(1)
	box.border_width_bottom = 2
	box.set_corner_radius_all(maxi(2, size / 3))
	box.anti_aliasing = true
	box.anti_aliasing_size = 0.6
	box.content_margin_left = maxf(3.0, size * 0.5)
	box.content_margin_right = box.content_margin_left
	box.content_margin_top = 1.0
	box.content_margin_bottom = 0.0
	box.shadow_color = Color(edge, 0.18)
	box.shadow_size = 2
	return box


## One entry: cap + verb (or just the message for keyless pairs).
static func entry(
	key: String, verb: String, size := 7, verb_color := NeonPalette.UI_TEXT
) -> HBoxContainer:
	var out := HBoxContainer.new()
	out.mouse_filter = Control.MOUSE_FILTER_IGNORE
	out.add_theme_constant_override("separation", maxi(2, size / 3))
	if not key.is_empty():
		for k in key.split("/", false):
			out.add_child(cap(k, size))
	var label := HudParts.label(verb_color, size, true, false, true)
	label.text = verb
	label.add_theme_constant_override("outline_size", 3)
	out.add_child(label)
	return out


## A row of entries for a hint text, [param gap] pixels apart.
static func row(text: String, size := 7, gap := 9) -> HBoxContainer:
	var out := HBoxContainer.new()
	out.mouse_filter = Control.MOUSE_FILTER_IGNORE
	out.alignment = BoxContainer.ALIGNMENT_CENTER
	out.add_theme_constant_override("separation", gap)
	for p: Array in split(text):
		var keyless: bool = str(p[0]).is_empty()
		out.add_child(
			entry(p[0], p[1], size, NeonPalette.UI_TEXT if keyless else NeonPalette.UI_TEXT_DIM)
		)
	return out
