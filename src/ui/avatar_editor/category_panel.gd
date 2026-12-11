class_name AvatarCategoryPanel
extends HBoxContainer
## Left side of the editor: category bar, options of the category, color swatches.
## Adapts automatically between Voxel (Pixel-Figuren) and Smooth (3D-Figuren / NivopixelV2).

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
const SMOOTH_COLOR_ROLES: Dictionary = {
	"koerper": ["haut"],
	"kopf": ["gehaeuse"],
	"gesicht": ["gesicht"],
	"haare": ["haar", "kopfbedeckung"],
	"outfit": ["oberteil", "unterteil", "jacke", "schuhe"],
	"accessoires": ["neon"],
}

var current: String = "kopf"
var smooth_mode: bool = false
var _bar: VBoxContainer
var _tabs: Dictionary = {}
var _scroll: ScrollContainer
var _content: VBoxContainer
var _catalog: AvatarCatalog


func setup(catalog: AvatarCatalog, smooth: bool = false) -> void:
	_catalog = catalog
	smooth_mode = smooth
	add_theme_constant_override("separation", 8)
	_bar = VBoxContainer.new()
	_bar.custom_minimum_size.x = 92
	_bar.add_theme_constant_override("separation", 3)
	add_child(_bar)
	_rebuild_tabs()
	_scroll = ScrollContainer.new()
	_scroll.custom_minimum_size.x = 176
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.follow_focus = true
	add_child(_scroll)
	_content = VBoxContainer.new()
	_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_content.add_theme_constant_override("separation", 4)
	_scroll.add_child(_content)


## Switches between Voxel and 3D-Figuren tabs; returns a valid category slot for the new mode.
func set_smooth_mode(enabled: bool) -> String:
	smooth_mode = enabled
	_rebuild_tabs()
	if not _active_slots().has(current):
		current = "outfit" if smooth_mode else "oberteil"
	return current


## Shows the options of [param slot] for [param cfg].
func show_category(slot: String, cfg: AvatarConfig) -> void:
	if not _tabs.has(slot):
		slot = _active_slots()[0]
	var same_slot := slot == current
	var saved_scroll := _scroll.scroll_vertical if same_slot and _scroll != null else 0
	current = slot
	(_tabs[slot] as Button).button_pressed = true
	var focused := _focused_key()
	for c: Node in _content.get_children():
		_content.remove_child(c)
		c.queue_free()
	_content.add_child(AvatarUiStyle.heading(str(AvatarLabels.CATEGORIES[slot]).to_upper()))
	_fill_options(slot, cfg)
	var roles: Array = (SMOOTH_COLOR_ROLES if smooth_mode else COLOR_ROLES).get(slot, [])
	var hat_id := str(cfg.parts.get("kopfbedeckung", "keine"))
	for role: String in roles:
		if role == "kopfbedeckung" and V2Mapping.FIXED_COLOR_HATS.has(hat_id):
			continue
		_swatches(role, int(cfg.colors.get(role, 0)))
	_refocus(focused)
	if _scroll != null:
		if same_slot:
			_scroll.set_deferred("scroll_vertical", saved_scroll)
		else:
			_scroll.scroll_vertical = 0


## Focus on the category tab (start with keyboard or gamepad).
func focus_tab(slot: String) -> void:
	if _tabs.has(slot) and is_inside_tree():
		(_tabs[slot] as Button).grab_focus()


## The neighboring category in direction [param step] (Q/E, LB/RB).
func neighbor(step: int) -> String:
	var slots := _active_slots()
	return slots[posmod(slots.find(current) + step, slots.size())]


func _active_slots() -> Array[String]:
	return V2Mapping.SLOTS if smooth_mode else AvatarCatalog.SLOTS


func _rebuild_tabs() -> void:
	for c: Node in _bar.get_children():
		_bar.remove_child(c)
		c.queue_free()
	_tabs.clear()
	var group := ButtonGroup.new()
	for slot: String in _active_slots():
		var b: NeonButton = AvatarUiStyle.button(
			str(AvatarLabels.CATEGORIES[slot]).to_upper(), true
		)
		b.button_group = group
		b.custom_minimum_size.y = 18
		b.pressed.connect(func() -> void: category_selected.emit(slot))
		_bar.add_child(b)
		_tabs[slot] = b


func _fill_options(slot: String, cfg: AvatarConfig) -> void:
	if slot == "koerper":
		_height_slider(cfg.height)
		if smooth_mode:
			_content.add_child(AvatarUiStyle.caption("Körperform"))
			var form_now := cfg.v2_form if not cfg.v2_form.is_empty() else "mittel_kurvig"
			_option_grid("form", V2Mapping.FORMS, [form_now])
	elif slot == "gesicht":
		_option_grid(slot, _catalog.options(slot), [cfg.expression])
	elif slot == "accessoires":
		var acc_opts := V2Mapping.ACCESSORIES if smooth_mode else _catalog.options(slot)
		_option_grid(slot, acc_opts, cfg.accessories)
	elif slot == "haare":
		_fill_hair_options(cfg)
	elif slot == "outfit":
		_option_grid("outfit", V2Mapping.OUTFITS, [V2Mapping.outfit_id_for(cfg)])
	elif slot == "kopf" and smooth_mode:
		var head_id := str(cfg.parts.get("kopf", "crt"))
		if head_id == "flach":
			head_id = "laptop"
		_option_grid("kopf", V2Mapping.HEADS, [head_id])
	else:
		_option_grid(slot, _catalog.options(slot), [str(cfg.parts.get(slot, ""))])


func _fill_hair_options(cfg: AvatarConfig) -> void:
	var hair_id := str(cfg.parts.get("frisur", "glatze"))
	var hat_id := str(cfg.parts.get("kopfbedeckung", "keine"))
	if smooth_mode:
		hair_id = str(V2Mapping.HAIR_FALLBACK.get(hair_id, hair_id))
		hat_id = str(V2Mapping.HAT_FALLBACK.get(hat_id, hat_id))
		if hat_id == "hut":
			hat_id = "zylinder"
		elif hat_id == "helm":
			hat_id = "bauhelm"
	else:
		hair_id = V2Mapping.to_voxel_hair(hair_id)
		hat_id = V2Mapping.to_voxel_hat(hat_id)
	var hair_opts := V2Mapping.FRISUREN if smooth_mode else _catalog.options("frisur")
	var hat_opts := V2Mapping.KOPFBEDECKUNGEN if smooth_mode else _catalog.options("kopfbedeckung")
	_content.add_child(AvatarUiStyle.caption("Frisur"))
	_option_grid("frisur", hair_opts, [hair_id])
	_content.add_child(AvatarUiStyle.caption("Kopfbedeckung"))
	_option_grid("kopfbedeckung", hat_opts, [hat_id])


## Key of the focused field in the options area; "" if the focus is elsewhere.
func _focused_key() -> String:
	var owner_node := get_viewport().gui_get_focus_owner() if is_inside_tree() else null
	if owner_node == null or not _content.is_ancestor_of(owner_node):
		return ""
	return str(owner_node.get_meta(KEY_META, ""))


## Refocuses the same entry after a rebuild.
func _refocus(key: String) -> void:
	if key.is_empty():
		return
	for c: Node in _content.find_children("*", "Control", true, false):
		if str(c.get_meta(KEY_META, "")) == key:
			(c as Control).grab_focus()
			return
	focus_tab(current)


func _option_grid(slot: String, ids: Array[String], selected: Array) -> void:
	var labels: Array[String] = []
	var max_len := 0
	for id: String in ids:
		var text := AvatarLabels.option(slot, id)
		labels.append(text)
		max_len = maxi(max_len, text.length())
	var grid := GridContainer.new()
	var single_col := (
		max_len > 9 or slot in ["haare", "frisur", "kopfbedeckung", "outfit", "form"]
	)
	grid.columns = 1 if single_col else 2
	grid.add_theme_constant_override("h_separation", 3)
	grid.add_theme_constant_override("v_separation", 3)
	_content.add_child(grid)
	for i: int in ids.size():
		var id: String = ids[i]
		var b: NeonButton = AvatarUiStyle.button(labels[i], true)
		b.custom_minimum_size = Vector2(171 if grid.columns == 1 else 84, 16)
		b.clip_text = true
		b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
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
	s.custom_minimum_size = Vector2(170, 16)
	s.set_meta(KEY_META, "groesse")
	s.value_changed.connect(func(v: float) -> void: height_changed.emit(v))
	_content.add_child(s)
