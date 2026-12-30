class_name WorkshopVinyls
extends PanelContainer
## Choosing a vinyl: the motifs of one group ([VinylList]) as small pictures, the group in the
## line above. Direction keys step through the motifs, F / E (pad X) turns to the next group.

## Choice [param i] of [member list] was clicked.
signal picked(i: int)
signal turned

const PLACE := Rect2(16, 104, 172, 186)
const COLUMNS := 2
const ROWS := 5
const TILE := Vector2(76, 27)
## Least difference in brightness between a motif and the ground behind it.
const CONTRAST := 0.15

## The choices as in [method WorkshopCatalog.choices]; the first takes the layer off.
var list: Array[Dictionary] = []
var _group := 0
var _groups: Array = []
var _title: Label
var _pages: Label
var _grid := GridContainer.new()
## What the grid shows, so a new colour on the car does not build it again.
var _shown := ""


func _init() -> void:
	add_theme_stylebox_override("panel", NeonMenuStyle.panel(5.0))
	position = PLACE.position
	size = PLACE.size
	visible = false
	NeonMenuStyle.glass_panel(self, NeonMenuBg.Kind.PANEL, NeonMenuStyle.RADIUS_WINDOW)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 2)
	add_child(col)
	var head := HBoxContainer.new()
	col.add_child(head)
	WorkshopView._arrow(head, &"left", turn.bind(-1))
	_title = WorkshopWidgets.label(head, "", 8, WorkshopWidgets.TEXT, true)
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_pages = WorkshopWidgets.label(head, "", 6, WorkshopWidgets.DIM)
	WorkshopView._arrow(head, &"right", turn.bind(1))
	_grid.columns = COLUMNS
	_grid.add_theme_constant_override("h_separation", 3)
	_grid.add_theme_constant_override("v_separation", 2)
	col.add_child(_grid)


## Opens the group of motif [param id], or stays where it was.
func open(id: String) -> void:
	_groups = VinylList.groups()
	for i: int in _groups.size():
		if not id.is_empty() and _groups[i][0] == VinylList.group_of(id):
			_group = i
	_fill()


func turn(by: int) -> void:
	_group = wrapi(_group + by, 0, _groups.size())
	_fill()
	turned.emit()


func handle(event: InputEvent) -> bool:
	if visible and event.is_action_pressed("interact"):
		turn(1)
		return true
	return false


func _fill() -> void:
	list = [{"wert": "", "name": "Kein Vinyl"}]
	for id: String in VinylList.of_group(_groups[_group][0]):
		list.append({"wert": id, "name": VinylList.named(VinylList.motif(id))})


## Shows the page with choice [param at]; [param paint] is the colour behind the motifs.
func show_choice(on: bool, at: int, paint: Color) -> void:
	visible = on
	if not on or list.is_empty():
		return
	var per_page := COLUMNS * ROWS
	var page := maxi(at, 0) / per_page
	_title.text = str(_groups[_group][1])
	_pages.text = "%d/%d" % [page + 1, ceili(float(list.size()) / per_page)]
	var shown := "%d %d %s" % [_group, page, paint.to_html()]
	if shown != _shown:
		_shown = shown
		for c: Node in _grid.get_children():
			_grid.remove_child(c)
			c.queue_free()
		for i: int in range(page * per_page, mini(list.size(), (page + 1) * per_page)):
			_grid.add_child(_tile(i, paint))
	for k: int in _grid.get_child_count():
		var tile := _grid.get_child(k) as Control
		tile.set_meta(&"an", page * per_page + k == at)
		tile.queue_redraw()


func _tile(i: int, paint: Color) -> Control:
	var behind := _behind(str(list[i]["wert"]), paint)
	var tile := Control.new()
	tile.custom_minimum_size = TILE
	tile.tooltip_text = str(list[i]["name"])
	tile.draw.connect(
		func() -> void:
			tile.draw_rect(Rect2(Vector2.ZERO, TILE), behind)
			if tile.get_meta(&"an", false):
				tile.draw_rect(Rect2(-1, -1, TILE.x + 2, TILE.y + 2), WorkshopWidgets.accent, false)
	)
	tile.gui_input.connect(
		func(event: InputEvent) -> void:
			var click := event as InputEventMouseButton
			if click != null and click.pressed and click.button_index == MOUSE_BUTTON_LEFT:
				picked.emit(i)
	)
	var id := str(list[i]["wert"])
	var picture := VinylThumb.of(id, TILE)
	if picture != null:
		tile.add_child(picture)
	else:
		var light := behind.get_luminance() > 0.45
		var ink := NeonPalette.NIGHT_SKY if light else NeonPalette.UI_TEXT
		var name := WorkshopWidgets.label(tile, str(list[i]["name"]), 7, ink)
		name.set_anchors_preset(Control.PRESET_FULL_RECT)
		name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		name.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return tile


## The car's paint, or another ground if the main colour of motif [param id] would vanish on it.
static func _behind(id: String, paint: Color) -> Color:
	var colours: Array = VinylList.motif(id).get("farben", [])
	if colours.is_empty() or str(colours[0]).is_empty():
		return paint
	var ink := Color(str(colours[0])).get_luminance()
	if absf(ink - paint.get_luminance()) > CONTRAST:
		return paint
	return NeonPalette.MARKING_WHITE if ink < 0.4 else NeonPalette.ROOF_PROP
