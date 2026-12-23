class_name KeyCap
extends RefCounted
## Key prompts as small glass key caps in the look of the menus ([NeonMenuStyle]): the key in
## Plex Mono, optically centred ([KeyCapLabel]), on a dark cap with a violet edge, the verb next
## to it in calm Plex Sans. Every key shown anywhere in the game is one of these.

## Edge and glow colour, the violet of the menus.
const EDGE := NeonPalette.NEON_VIOLET
## Line height of IBM Plex Mono as a share of the font size.
const LINE := 1.3
## Separator between entries in hint texts ("WASD: laufen · Q/E: drehen").
const SEP := " · "


## One hint entry: [key, verb] pairs → "key: verb · key: verb" (the format [InputHint] and
## [PadGlyphs] work on). A pair with an empty key is a plain message.
static func join(pairs: Array) -> String:
	var parts: PackedStringArray = []
	for p: Array in pairs:
		parts.append(p[1] if str(p[0]).is_empty() else "%s: %s" % [p[0], p[1]])
	return SEP.join(parts)


## Splits a hint text back into [key, verb] pairs; parts without "key: " (at most [param limit]
## letters) become ["", text].
static func split(text: String, limit := 16) -> Array:
	var out: Array = []
	for part in text.split("·", false):
		var s := part.strip_edges()
		if s.is_empty():
			continue
		var colon := s.find(": ")
		if colon <= 0 or colon > limit:
			out.append(["", s])
		else:
			out.append([s.substr(0, colon), s.substr(colon + 2)])
	return out


## A key cap with [param key]; [param size] is the font size, [param edge] its rim colour.
## Caps are at least as wide as high, so single letters sit on square keys.
static func cap(key: String, size := 7, edge := EDGE) -> PanelContainer:
	var out := PanelContainer.new()
	out.mouse_filter = Control.MOUSE_FILTER_IGNORE
	out.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var box := cap_box(edge, size)
	if key.length() == 1:
		box.content_margin_left = 1.0
		box.content_margin_right = 1.0
	out.add_theme_stylebox_override("panel", box)
	var label := KeyCapLabel.new(size)
	label.text = key
	out.add_child(label)
	# From the font, not measured: outside the scene tree a label reports a default size.
	var side := ceilf(size * LINE) + 3.0
	out.custom_minimum_size = Vector2(side, side)
	return out


## Dark glass cap: 1 px rim, a lower edge twice as thick (the cap's "depth") and padding.
static func cap_box(edge: Color, size := 7) -> StyleBoxFlat:
	var box := NeonMenuStyle.box(
		Color(NeonMenuColors.deep.lightened(0.05), 0.95),
		Color(edge.lerp(NeonPalette.MOON, 0.35), 0.8),
		clampi(size / 2, 3, 6),
		0.0,
		maxf(3.0, size * 0.5),
		0.0
	)
	box.border_width_bottom = 2
	return box


## One entry: cap + verb (or just the message for keyless pairs).
static func entry(
	key: String, verb: String, size := 7, verb_color := NeonPalette.UI_TEXT
) -> HBoxContainer:
	var out := HBoxContainer.new()
	out.mouse_filter = Control.MOUSE_FILTER_IGNORE
	out.add_theme_constant_override("separation", maxi(3, size / 2))
	if not key.is_empty():
		for k in key.split("/", false):
			out.add_child(cap(k.strip_edges(), size))
	var label := HudParts.label(verb_color, size, true)
	label.text = verb
	label.add_theme_constant_override("outline_size", 3)
	out.add_child(label)
	return out


## A row of entries for a hint text, [param gap] pixels apart.
static func row(text: String, size := 7, gap := 9, limit := 16) -> HBoxContainer:
	var out := HBoxContainer.new()
	out.mouse_filter = Control.MOUSE_FILTER_IGNORE
	out.alignment = BoxContainer.ALIGNMENT_CENTER
	out.add_theme_constant_override("separation", gap)
	for p: Array in split(text, limit):
		var keyless: bool = str(p[0]).is_empty()
		out.add_child(
			entry(p[0], p[1], size, NeonPalette.UI_TEXT if keyless else NeonPalette.UI_TEXT_DIM)
		)
	return out
