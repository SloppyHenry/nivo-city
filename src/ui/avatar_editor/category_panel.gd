class_name AvatarCategoryPanel
extends HBoxContainer
## Linke Seite des Editors: Kategorienleiste, Optionen der Kategorie, Farbfelder.

signal category_selected(slot: String)
signal option_chosen(slot: String, id: String)
signal color_chosen(role: String, index: int)
signal height_changed(value: float)

const KEY_META := &"feld"
const COLOR_ROLES: Dictionary = {
	"koerper": ["haut"],
	"kopf": ["gehaeuse", "neon"],
	"gesicht": ["gesicht"],
	"haare": ["haar", "kopfbedeckung"],
	"oberteil": ["oberteil"],
	"jacke": ["jacke"],
	"hose": ["unterteil"],
	"schuhe": ["schuhe"],
	"accessoires": ["neon"],
}

var current: String = "kopf"
var _tabs: Dictionary = {}
var _content: VBoxContainer
var _catalog: AvatarCatalog


func setup(catalog: AvatarCatalog) -> void:
	_catalog = catalog
	add_theme_constant_override("separation", 8)
	var bar := VBoxContainer.new()
	bar.custom_minimum_size.x = 92
	bar.add_theme_constant_override("separation", 3)
	add_child(bar)
	var group := ButtonGroup.new()
	for slot: String in AvatarCatalog.SLOTS:
		var b: NeonButton = AvatarUiStyle.button(
			str(AvatarLabels.CATEGORIES[slot]).to_upper(), true
		)
		b.button_group = group
		b.custom_minimum_size.y = 18
		b.pressed.connect(func() -> void: category_selected.emit(slot))
		bar.add_child(b)
		_tabs[slot] = b
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size.x = 176
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	add_child(scroll)
	_content = VBoxContainer.new()
	_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_content.add_theme_constant_override("separation", 4)
	scroll.add_child(_content)


## Zeigt die Optionen von [param slot] für [param cfg].
func show_category(slot: String, cfg: AvatarConfig) -> void:
	current = slot
	(_tabs[slot] as Button).button_pressed = true
	var focused := _focused_key()
	for c: Node in _content.get_children():
		_content.remove_child(c)
		c.queue_free()
	_content.add_child(AvatarUiStyle.heading(str(AvatarLabels.CATEGORIES[slot]).to_upper()))
	if slot == "koerper":
		_height_slider(cfg.height)
	elif slot == "gesicht":
		_option_grid(slot, _catalog.options(slot), [cfg.expression])
	elif slot == "accessoires":
		_option_grid(slot, _catalog.options(slot), cfg.accessories)
	elif slot == "haare":
		_content.add_child(AvatarUiStyle.caption("Frisur"))
		_option_grid("frisur", _catalog.options("frisur"), [str(cfg.parts.get("frisur", "glatze"))])
		_content.add_child(AvatarUiStyle.caption("Kopfbedeckung"))
		_option_grid(
			"kopfbedeckung",
			_catalog.options("kopfbedeckung"),
			[str(cfg.parts.get("kopfbedeckung", "keine"))]
		)
	else:
		_option_grid(slot, _catalog.options(slot), [str(cfg.parts.get(slot, ""))])
	for role: String in COLOR_ROLES[slot]:
		_swatches(role, int(cfg.colors.get(role, 0)))
	_refocus(focused)


## Fokus auf den Reiter der Kategorie (Start mit Tastatur oder Gamepad).
func focus_tab(slot: String) -> void:
	(_tabs[slot] as Button).grab_focus()


## Die Nachbar-Kategorie in [param step] Richtung (Q/E, LB/RB).
func neighbor(step: int) -> String:
	var slots := AvatarCatalog.SLOTS
	return slots[posmod(slots.find(current) + step, slots.size())]


## Schlüssel des fokussierten Felds im Optionsbereich; "" wenn der Fokus woanders ist.
func _focused_key() -> String:
	var owner_node := get_viewport().gui_get_focus_owner() if is_inside_tree() else null
	if owner_node == null or not _content.is_ancestor_of(owner_node):
		return ""
	return str(owner_node.get_meta(KEY_META, ""))


## Nach dem Neuaufbau denselben Eintrag wieder fokussieren.
func _refocus(key: String) -> void:
	if key.is_empty():
		return
	for c: Node in _content.find_children("*", "Control", true, false):
		if str(c.get_meta(KEY_META, "")) == key:
			(c as Control).grab_focus()
			return
	focus_tab(current)


func _option_grid(slot: String, ids: Array[String], selected: Array) -> void:
	var grid := GridContainer.new()
	grid.columns = 1 if slot in ["haare", "frisur", "kopfbedeckung"] else 2
	grid.add_theme_constant_override("h_separation", 3)
	grid.add_theme_constant_override("v_separation", 3)
	_content.add_child(grid)
	for id: String in ids:
		var b: NeonButton = AvatarUiStyle.button(AvatarLabels.option(slot, id), true)
		b.custom_minimum_size = Vector2(171 if grid.columns == 1 else 84, 16)
		b.clip_text = true
		b.button_pressed = selected.has(id)
		b.set_meta(KEY_META, "%s:%s" % [slot, id])
		b.pressed.connect(func() -> void: option_chosen.emit(slot, id))
		grid.add_child(b)


func _swatches(role: String, selected: int) -> void:
	_content.add_child(AvatarUiStyle.caption(AvatarLabels.COLOR_NAMES[role]))
	var row := GridContainer.new()
	row.columns = 10
	_content.add_child(row)
	for i: int in AvatarColors.color_count(role):
		var b: Button = AvatarUiStyle.swatch(AvatarColors.color_of(role, i), i == selected)
		b.set_meta(KEY_META, "%s#%d" % [role, i])
		b.pressed.connect(func() -> void: color_chosen.emit(role, i))
		row.add_child(b)


func _height_slider(value: float) -> void:
	_content.add_child(AvatarUiStyle.caption("Größe"))
	var s := HSlider.new()
	s.min_value = 0.85
	s.max_value = 1.15
	s.step = 0.01
	s.value = value
	s.custom_minimum_size = Vector2(170, 10)
	s.set_meta(KEY_META, "groesse")
	s.value_changed.connect(func(v: float) -> void: height_changed.emit(v))
	_content.add_child(s)
