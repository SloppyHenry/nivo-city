class_name MinimapFrame
extends Control
## Glass rim of the round [Minimap], with an "N" where north is (the map turns with the player)
## and two round zoom buttons on the lower right of the rim. It masks the drawing.

## A zoom button was pressed; factor < 1 zooms in.
signal zoomed(factor: float)

## Width of the rim.
const RIM := 3.0
const ZOOM_BUTTON := 14.0
const NORTH := 12.0
## Places of the zoom buttons on the rim (radians, 0 = right, clockwise).
const ZOOM_AT: Array[float] = [0.32, 0.72]

var _map := PanelContainer.new()
var _ring := PanelContainer.new()
var _north := PanelContainer.new()


## [param canvas] draws the map, [constant Minimap.SIZE] pixels large.
func _init(canvas: Control) -> void:
	name = "Frame"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var side := Minimap.SIZE + Vector2(RIM, RIM) * 2.0
	custom_minimum_size = side
	_ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ring.size = side
	add_child(_ring)
	_map.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_map.position = Vector2(RIM, RIM)
	_map.size = Minimap.SIZE
	_map.clip_children = CanvasItem.CLIP_CHILDREN_AND_DRAW
	canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_map.add_child(canvas)
	add_child(_map)
	_north.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_north.custom_minimum_size = Vector2(NORTH, NORTH)
	var letter := HudParts.label(NeonPalette.UI_TEXT, Minimap.FONT_SIZE - 1, false, true)
	letter.text = "N"
	letter.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	letter.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_north.add_child(letter)
	add_child(_north)
	for inward: bool in [true, false]:
		_zoom_button(inward)
	show_heading(0.0)


## Draws the rim in [param look]; without panels only the map keeps a ground.
func use_look(look: HudLook) -> void:
	HudParts.set_glass(_ring, look, int(size_of_rim()), Vector2.ZERO)
	HudParts.set_glass(_north, look, int(NORTH * 0.5), Vector2.ZERO)
	var ground := map_box(int(Minimap.SIZE.x * 0.5), 0.94 if look.framed else 0.6)
	ground.corner_detail = 20
	_map.add_theme_stylebox_override("panel", ground)


## Moves the "N" for a map with [param heading] up.
func show_heading(heading: float) -> void:
	var north := Minimap.to_map(Vector2.UP, Vector2.ZERO, heading, 1.0)
	_north.position = _on_rim(north.angle(), NORTH)


static func size_of_rim() -> float:
	return Minimap.SIZE.x * 0.5 + RIM


## Dark ground of a drawn map, the rim of a menu card; flat, because it masks the drawing.
static func map_box(radius: int, alpha: float) -> StyleBoxFlat:
	return NeonMenuStyle.box(
		Color(NeonPalette.SIGN_PANEL, alpha),
		Color(NeonMenuColors.violet, 0.45),
		radius,
		0.0,
		0.0,
		0.0
	)


func _zoom_button(inward: bool) -> void:
	var b := HudParts.icon_button(
		&"plus" if inward else &"minus", NeonPalette.UI_TEXT, ZOOM_BUTTON, 8.0
	)
	b.name = "ZoomIn" if inward else "ZoomOut"
	b.tooltip_text = "Reinzoomen" if inward else "Rauszoomen"
	b.position = _on_rim(ZOOM_AT[0 if inward else 1], ZOOM_BUTTON)
	b.pressed.connect(func() -> void: zoomed.emit(1.0 / 1.5 if inward else 1.5))
	add_child(b)


## Top left corner of a [param side] wide badge centred on the rim at [param angle].
static func _on_rim(angle: float, side: float) -> Vector2:
	var middle := Vector2(size_of_rim(), size_of_rim())
	return (
		middle + Vector2.from_angle(angle) * (size_of_rim() - RIM * 0.5) - Vector2(side, side) * 0.5
	)
