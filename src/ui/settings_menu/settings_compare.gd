class_name SettingsCompare
extends VBoxContainer
## Two pictures of the same spot in the city for the option under the cursor: the reference
## on top, the chosen value below. Hidden for options whose effect no picture shows.
## The pictures are taken in the game by tools/dev/bilder/settings_shot.gd (`-- vorschau`).

const DIR := "res://assets/ui/settings/"
const PICTURE := Vector2(148.0, 83.0)
## Option -> values with a picture, in rising order. File: `<option>_<index>.webp`.
const LEVELS := {
	&"preset": [0, 1, 2, 3],
	&"render_height": [180, 270, 360, 540, 720],
	&"glow": [0.0, 0.5, 1.0, 1.5, 2.0],
	&"fog": [0.0, 0.4, 0.6, 0.8, 1.0],
	&"fov": [60, 80, 100],
	&"scanlines": [false, true],
	&"brightness": [0.5, 1.0, 1.5],
	&"contrast": [0.5, 1.0, 1.5],
	&"saturation": [0.0, 1.0, 2.0],
}

var _pictures: Array[TextureRect] = []
var _captions: Array[Label] = []


func _init() -> void:
	add_theme_constant_override("separation", 3)
	for i: int in 2:
		var frame := PanelContainer.new()
		var box := NeonMenuStyle.box(
			Color(NeonPalette.NIGHT_SKY, 1.0),
			NeonMenuStyle.rim,
			NeonMenuStyle.RADIUS,
			4.0,
			1.0,
			1.0
		)
		frame.add_theme_stylebox_override("panel", box)
		add_child(frame)
		var picture := TextureRect.new()
		picture.custom_minimum_size = PICTURE
		picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		frame.add_child(picture)
		_pictures.append(picture)
		_captions.append(
			SettingsChrome.GlassLabel.make(
				self, NeonPalette.UI_TEXT, NeonMenuStyle.SIZE_SMALL, false
			)
		)


## Shows [param option] at [param value]; without pictures for it only the room stays, so the
## menu keeps its size from row to row.
func show_option(option: StringName, value: Variant) -> void:
	var shown := LEVELS.has(option)
	if option == &"preset" and int(value) == SettingsOptions.Preset.CUSTOM:
		shown = false
	modulate.a = 1.0 if shown else 0.0
	if not shown:
		return
	var chosen := level_of(option, value)
	var other := reference_for(option, chosen)
	_show(0, option, other, "Zum Vergleich: " + _name_of(option, LEVELS[option][other]))
	_show(1, option, chosen, "Gewählt: " + _name_of(option, value))


## Index of the picture closest to [param value].
static func level_of(option: StringName, value: Variant) -> int:
	var levels: Array = LEVELS[option]
	var best := 0
	for i: int in levels.size():
		if absf(float(levels[i]) - float(value)) < absf(float(levels[best]) - float(value)):
			best = i
	return best


## The level to compare with: the lowest, for the lowest itself the highest.
static func reference_for(option: StringName, chosen: int) -> int:
	return (LEVELS[option] as Array).size() - 1 if chosen == 0 else 0


static func path_of(option: StringName, level: int) -> String:
	return "%s%s_%d.webp" % [DIR, option, level]


func _show(slot: int, option: StringName, level: int, caption: String) -> void:
	_pictures[slot].texture = load(path_of(option, level)) as Texture2D
	_captions[slot].text = caption


## Text of [param value] as in the option's row.
static func _name_of(option: StringName, value: Variant) -> String:
	if value is bool:
		return "An" if value else "Aus"
	match option:
		&"preset":
			return SettingsOptions.preset_label(value)
		&"render_height":
			return SettingsOptions.render_height_label(value)
		&"fog":
			return SliderRow.format_percent(value)
		&"fov":
			return "%d°" % int(value)
	return SliderRow.format_decimal(value)
