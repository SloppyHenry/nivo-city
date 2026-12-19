class_name MapCheckToast
extends CanvasLayer
## Short notice over everything (also over the loading screen and in play mode), e.g.
## "Spiel startet trotz 2 Fehlern". Disappears by itself after [constant TIME] s.

const TIME := 5.0
const FONT_SIZE := 8

var _label := Label.new()
var _ttl := 0.0


func _ready() -> void:
	name = "PruefHinweis"
	layer = 60
	var box := PanelContainer.new()
	box.name = "Rahmen"
	box.theme = UiTheme.build()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	box.offset_top = 28.0
	box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_label.name = "Text"
	_label.add_theme_font_size_override(&"font_size", FONT_SIZE)
	_label.add_theme_color_override(&"font_color", NeonPalette.SIGNAL_YELLOW)
	box.add_child(_label)
	add_child(box)
	visible = false


## Shows [param text] for [constant TIME] s.
func show_text(text: String) -> void:
	_label.text = text
	_ttl = TIME
	visible = true


func text() -> String:
	return _label.text if visible else ""


func _process(delta: float) -> void:
	if _ttl <= 0.0:
		return
	_ttl -= delta
	if _ttl <= 0.0:
		visible = false
