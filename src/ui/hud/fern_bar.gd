class_name FernBar
extends CanvasLayer
## Code bar while hosting (docs/multiplayer/REMOTE_ACCESS.md, "Listen server"): server code, copy, copy
## link, reroll, and how the guests are connected (direct/relay).

const REFRESH := 1.0

var _fern: FernHost
var _code := Label.new()
var _guests := Label.new()
var _left: float = 0.0


func _init(fern: FernHost) -> void:
	_fern = fern
	layer = 5
	name = "FernBar"


func _ready() -> void:
	var panel := PanelContainer.new()
	panel.theme = UiTheme.build()
	panel.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	panel.position = Vector2(-430.0, 8.0)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	_code.add_theme_color_override("font_color", NeonPalette.NEON_YELLOW)
	row.add_child(_code)
	row.add_child(_button("Kopieren", func() -> void: DisplayServer.clipboard_set(_fern.code())))
	row.add_child(
		_button("Link", func() -> void: DisplayServer.clipboard_set(FernAddress.link(_fern.code())))
	)
	row.add_child(_button("Neu", _fern.reroll_code))
	_guests.add_theme_color_override("font_color", NeonPalette.UI_TEXT_DIM)
	row.add_child(_guests)
	panel.add_child(row)
	add_child(panel)
	_update()


func _process(delta: float) -> void:
	_left -= delta
	if _left <= 0.0:
		_left = REFRESH
		_update()


## Bar text from [param info] ({code, status, direkt, relay}).
static func describe(info: Dictionary) -> PackedStringArray:
	var code := str(info.get("code", ""))
	var first := "Code: %s" % code if not code.is_empty() else str(info.get("status", "…"))
	var second := "%d direkt · %d Relay" % [int(info.get("direkt", 0)), int(info.get("relay", 0))]
	return PackedStringArray([first, second])


func _update() -> void:
	var text := FernBar.describe(_fern.info())
	_code.text = text[0]
	_guests.text = text[1]


func _button(label: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = label
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(cb)
	return b
