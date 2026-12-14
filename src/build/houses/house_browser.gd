class_name HouseBrowser
extends PanelContainer
## Window on the right side for the "House" tool: main category (city) and
## sub category (district / tab) on top, below a scrollable grid of model
## thumbnails. A click picks the model; [HouseBar] owns the selection state.

signal city_selected(index: int)
signal tab_selected(index: int)
signal model_selected(index: int)

const WIDTH := 236.0
const TILE := Vector2(68.0, 60.0)
const COLUMNS := 3

var _city: OptionButton
var _tab: OptionButton
var _grid: GridContainer
var _scroll: ScrollContainer
var _group := ButtonGroup.new()
var _tiles: Array[Button] = []


func _ready() -> void:
	name = "Hausauswahl"
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_and_offsets_preset(Control.PRESET_RIGHT_WIDE)
	# Left of the properties panel, which keeps the house parameters.
	offset_right = -(BuildDockLayout.MARGIN + BuildDockLayout.RIGHT_W + 5.0)
	offset_left = offset_right - WIDTH
	offset_top = BuildDockLayout.SIDE_TOP
	offset_bottom = -(
		BuildDockLayout.MARGIN + BuildDockLayout.STATUS_H + BuildDockLayout.CATALOG_H + 9.0
	)
	add_theme_stylebox_override("panel", NeonMenuStyle.panel(5.0))
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 3)
	add_child(col)
	var title := Label.new()
	title.text = "HÄUSER"
	title.theme_type_variation = UiTheme.MENU_TITLE
	col.add_child(title)
	_city = _options(col, "Oberkategorie", city_selected)
	_tab = _options(col, "Unterkategorie", tab_selected)
	_scroll = ScrollContainer.new()
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	col.add_child(_scroll)
	_grid = GridContainer.new()
	_grid.columns = COLUMNS
	_grid.add_theme_constant_override("h_separation", 3)
	_grid.add_theme_constant_override("v_separation", 3)
	_scroll.add_child(_grid)


## Fills the main categories; [selected] is marked.
func set_cities(labels: Array, selected: int) -> void:
	_fill(_city, labels, selected)


## Fills the sub categories; [selected] is marked.
func set_tabs(labels: Array, selected: int) -> void:
	_fill(_tab, labels, selected)


## Shows the models [keys] as thumbnails; [selected] is marked.
func set_models(keys: Array[String], selected: int) -> void:
	if _grid == null:
		return
	for t: Button in _tiles:
		t.queue_free()
	_tiles.clear()
	for i: int in keys.size():
		_grid.add_child(_tile(keys[i], i))
	mark(selected)
	_scroll.scroll_vertical = 0


## Marks sub category [index] without emitting.
func mark_tab(index: int) -> void:
	if _tab != null and index >= 0 and index < _tab.item_count:
		_tab.select(index)


## Marks model [index] without emitting.
func mark(index: int) -> void:
	for i: int in _tiles.size():
		_tiles[i].set_pressed_no_signal(i == index)
	if _scroll != null and index >= 0 and index < _tiles.size():
		_scroll.ensure_control_visible.call_deferred(_tiles[index])


func _tile(key: String, index: int) -> Button:
	var b := Button.new()
	b.toggle_mode = true
	b.button_group = _group
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = TILE
	b.tooltip_text = BuildingCatalog.label_of(key)
	b.clip_contents = true
	var box := VBoxContainer.new()
	box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_theme_constant_override("separation", 0)
	b.add_child(box)
	var img := TextureRect.new()
	img.texture = BuildHelp.thumb_of(key)
	img.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	img.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	img.size_flags_vertical = Control.SIZE_EXPAND_FILL
	img.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(img)
	var lab := Label.new()
	lab.text = BuildingCatalog.label_of(key)
	lab.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lab.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	lab.add_theme_font_size_override("font_size", 7)
	lab.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(lab)
	b.pressed.connect(func() -> void: model_selected.emit(index))
	_tiles.append(b)
	return b


func _options(parent: Node, tip: String, sig: Signal) -> OptionButton:
	var o := OptionButton.new()
	o.tooltip_text = tip
	o.focus_mode = Control.FOCUS_NONE
	o.fit_to_longest_item = false
	o.item_selected.connect(func(i: int) -> void: sig.emit(i))
	parent.add_child(o)
	return o


func _fill(o: OptionButton, labels: Array, selected: int) -> void:
	if o == null:
		return
	o.clear()
	for t: String in labels:
		o.add_item(t)
	if selected >= 0 and selected < labels.size():
		o.select(selected)
