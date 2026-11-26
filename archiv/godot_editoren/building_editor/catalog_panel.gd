class_name CatalogPanel
extends PanelContainer
## Katalog des Gebäude-Editors: ein Tab je Gebiet ([BuildingCatalog]), Modelle
## mit Vorschaubild. Klick wählt eins, Strg/Shift-Klick mehrere (Auffüllen).

signal selection_changed(keys: Array[String])

const THUMBS := "res://assets/textures/building_thumbs/"

var _tabs: TabContainer
var _lists: Array[ItemList] = []


func _ready() -> void:
	custom_minimum_size = Vector2(170, 0)
	var box := StyleBoxFlat.new()
	box.bg_color = Color(NeonPalette.NIGHT_SKY, 0.88)
	box.border_color = NeonPalette.NEON_CYAN
	box.set_border_width_all(1)
	add_theme_stylebox_override(&"panel", box)
	_tabs = TabContainer.new()
	_tabs.clip_tabs = true
	_tabs.add_theme_font_size_override(&"font_size", 8)
	add_child(_tabs)
	var tabs := BuildingCatalog.tabs()
	for area: String in tabs:
		_add_tab(area, tabs[area])
	_tabs.tab_changed.connect(func(_i: int) -> void: _emit())


func _add_tab(area: String, keys: Array[String]) -> void:
	var list := ItemList.new()
	list.name = area.capitalize()
	list.select_mode = ItemList.SELECT_MULTI
	list.max_columns = 2
	list.same_column_width = true
	list.icon_mode = ItemList.ICON_MODE_TOP
	list.fixed_icon_size = Vector2i(48, 48)
	list.add_theme_font_size_override(&"font_size", 8)
	for key: String in keys:
		var path := THUMBS + key.replace("/", "__") + ".png"
		var icon: Texture2D = load(path) as Texture2D if ResourceLoader.exists(path) else null
		var i := list.add_item(BuildingCatalog.label_of(key), icon)
		list.set_item_metadata(i, key)
		list.set_item_tooltip(i, key)
	list.multi_selected.connect(func(_i: int, _s: bool) -> void: _emit())
	list.item_selected.connect(func(_i: int) -> void: _emit())
	_tabs.add_child(list)
	_lists.append(list)


## Gewählte Modelle im sichtbaren Tab.
func selected() -> Array[String]:
	var out: Array[String] = []
	var list := _lists[_tabs.current_tab]
	for i: int in list.get_selected_items():
		out.append(str(list.get_item_metadata(i)))
	return out


## Alle Modelle aller Tabs (für die Rechtecke).
func all_keys() -> Array[String]:
	var out: Array[String] = []
	for list: ItemList in _lists:
		for i: int in list.item_count:
			var key := str(list.get_item_metadata(i))
			if not out.has(key):
				out.append(key)
	return out


func _emit() -> void:
	selection_changed.emit(selected())
