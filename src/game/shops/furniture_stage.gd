class_name FurnitureStage
extends PanelContainer
## Stage of the furniture store menu above the card strip: the chosen piece large as a
## turning 3D preview ([FurniturePreview]) with name, size, price, own stock and a buy
## button. Fills the free space between the top bar, the properties panel and the cards.

signal buy_pressed

const WIDTH := 240.0

var preview := FurniturePreview.new()
var _name: Label
var _info: Label
var _buy: Button


func _ready() -> void:
	name = "Buehne"
	add_theme_stylebox_override("panel", NeonMenuStyle.panel(5.0))
	NeonMenuStyle.glass_panel(self)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 2)
	add_child(col)
	preview.size_flags_vertical = Control.SIZE_EXPAND_FILL
	preview.custom_minimum_size = Vector2(WIDTH - 12.0, 60.0)
	col.add_child(preview)
	_name = BuildDockLayout.label(col, "", NeonMenuStyle.SIZE_ROW, NeonPalette.MOON, true)
	_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_info = BuildDockLayout.label(col, "", NeonMenuStyle.SIZE_SMALL, NeonPalette.UI_TEXT_DIM)
	_info.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_child(row)
	_buy = BuildDockLayout.pill(&"coins", "Kaufen", true, buy_pressed.emit)
	_buy.tooltip_text = "In das Möbellager kaufen (Enter)"
	row.add_child(_buy)
	BuildDockLayout.label(row, "ziehen: drehen", NeonMenuStyle.SIZE_SMALL, NeonPalette.UI_TEXT_DIM)


## Places the stage centred between the top bar and [param bottom_gap] from the bottom.
func place(bottom_gap: float) -> void:
	set_anchors_preset(Control.PRESET_CENTER_TOP)
	anchor_bottom = 1.0
	offset_left = -WIDTH * 0.5
	offset_right = WIDTH * 0.5
	offset_top = BuildDockLayout.SIDE_TOP
	offset_bottom = -bottom_gap


## Shows [param offer] (`{teil, name, breite, tiefe, hoehe, preis}`) with [param stock]
## pieces in the storage; an empty offer hides the stage.
func show_offer(offer: Dictionary, stock: int, affordable: bool) -> void:
	visible = not offer.is_empty()
	if not visible:
		return
	if preview.teil != str(offer["teil"]):
		preview.show_piece(str(offer["teil"]))
	_name.text = str(offer["name"])
	var size_text := (
		(
			"%.2f × %.2f × %.2f m"
			% [float(offer["breite"]), float(offer["tiefe"]), float(offer["hoehe"])]
		)
		. replace(".", ",")
	)
	_info.text = (
		"%s · %s CR · im Lager: %d"
		% [size_text, NeonGlassStyle.format_num(int(offer["preis"])), stock]
	)
	_buy.disabled = not affordable
