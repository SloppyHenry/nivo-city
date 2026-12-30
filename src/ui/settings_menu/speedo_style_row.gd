class_name SpeedoStyleRow
extends VBoxContainer
## Settings row for the speed display: the style to pick and a preview of it. Takes effect at
## once and is saved with the display section.

const OPTION_ROW: PackedScene = preload("res://src/ui/components/setting_rows/option_row.tscn")
const LABELS := {"de": "Tacho-Stil", "en": "Speed display style"}
## The preview shows the drawing this much larger than its units.
const ZOOM := 1.6

var _row: OptionRow
var _frame := PanelContainer.new()
var _holder := Control.new()


func _ready() -> void:
	var english := TranslationServer.get_locale().to_lower().begins_with("en")
	_row = OPTION_ROW.instantiate() as OptionRow
	add_child(_row)
	_row.setup(LABELS["en" if english else "de"])
	_row.value_changed.connect(_pick)
	_frame.add_theme_stylebox_override("panel", NeonGlassStyle.empty_box(8, 8))
	_frame.add_child(NeonMenuBg.new(HudLook.of(0).kind, NeonMenuStyle.RADIUS_WINDOW))
	_frame.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_frame.add_child(_holder)
	add_child(_frame)
	Settings.changed.connect(func(_section: StringName) -> void: refresh())
	refresh()


func refresh() -> void:
	var id := Settings.data.display.speedometer_style
	_row.set_items(SpeedoStyles.names(TranslationServer.get_locale()), SpeedoStyles.IDS.find(id))
	for old: Node in _holder.get_children():
		old.free()
	var face := SpeedoStyles.make(id)
	face.set_values(
		88,
		0.55,
		82,
		Speedometer.range_text({"reichweite_m": 16400}, TranslationServer.get_locale())
	)
	face.scale = Vector2.ONE * ZOOM
	face.size = face.custom_minimum_size
	_holder.add_child(face)
	_holder.custom_minimum_size = face.custom_minimum_size * ZOOM


func _pick(index: int) -> void:
	Settings.data.display.speedometer_style = SpeedoStyles.IDS[index]
	Settings.commit(&"display")
