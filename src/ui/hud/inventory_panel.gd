class_name InventoryPanel
extends HudCard
## Key I opens the diegetic 3-column Nivo-Glass hologram inventory beside the player character:
## tabs (Gegenstände, Immobilien, Fahrzeuge, Gelt & Ruf), character stats spine, 2-column
## thumbnail grid and right detail inspector. Full mouse, keyboard and gamepad support.

signal requested(build: Callable)

const KEY := KEY_I
const TAB_KEY := KEY_TAB
const TABS := ["Gegenstände", "Immobilien", "Fahrzeuge", "Gelt & Ruf"]
const EMPTY := "(leer)"
## What using a thing is called, by its `nutzen`.
const USE_VERBS: Dictionary = {
	"essen": "Essen",
	"trinken": "Trinken",
	"pflege": "Benutzen",
	"heilen": "Einnehmen",
	"lesen": "Lesen",
}

## Key of the resident close by who could be given something; "" without one.
var gift_to := func() -> String: return ""
var tab := 0
var selected := 0
var _state: ClientState = null
var _note := ""
var _view: Dictionary = {}


func _init() -> void:
	super("InventoryPanel", 300.0, 60.0)
	add_to_group(MouseCapture.OVERLAY_GROUP)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	for c: Node in get_children():
		if c != label:
			c.visible = false
	_view = InventoryHoloView.build(self, _pick_tab, _close)


func _restyle() -> void:
	add_theme_stylebox_override("panel", StyleBoxEmpty.new())


func show_state(state: ClientState) -> void:
	_state = state
	_note = ""
	_clamp_selection()
	_refresh()


func show_refusal(_code: String, text: String) -> void:
	if not visible:
		return
	_note = text
	_refresh()


func _close() -> void:
	visible = false


func _pick_tab(idx: int) -> void:
	tab = posmod(idx, TABS.size())
	_note = ""
	_refresh()


func _unhandled_key_input(event: InputEvent) -> void:
	if HudCard.pressed(event, KEY):
		get_viewport().set_input_as_handled()
		visible = not visible
		if visible:
			_refresh()
		return
	if not visible:
		return
	if HudCard.pressed(event, KEY_ESCAPE):
		get_viewport().set_input_as_handled()
		visible = false
		return
	if HudCard.pressed(event, TAB_KEY):
		get_viewport().set_input_as_handled()
		_pick_tab(tab + 1)
		return
	if tab != 0 or _state == null:
		return
	var items: Array = _state.life.get("inventar", [])
	if items.is_empty():
		return
	if HudCard.pressed(event, KEY_UP):
		get_viewport().set_input_as_handled()
		selected = (selected - 1 + items.size()) % items.size()
		_refresh()
	elif HudCard.pressed(event, KEY_DOWN):
		get_viewport().set_input_as_handled()
		selected = (selected + 1) % items.size()
		_refresh()
	elif HudCard.pressed(event, KEY_V):
		get_viewport().set_input_as_handled()
		_emit_item_action("verkaufen", items)
	elif HudCard.pressed(event, KEY_ENTER):
		get_viewport().set_input_as_handled()
		_emit_item_action("benutzen", items)
	elif HudCard.pressed(event, KEY_G):
		get_viewport().set_input_as_handled()
		_give(items)
	elif HudCard.pressed(event, KEY_DELETE) or HudCard.pressed(event, KEY_BACKSPACE):
		get_viewport().set_input_as_handled()
		_emit_item_action("wegwerfen", items)


func _emit_item_action(action: String, items: Array) -> void:
	_clamp_selection()
	if items.is_empty():
		return
	var item_id := str((items[selected] as Dictionary).get("id", ""))
	if item_id.is_empty():
		return
	requested.emit(
		func(id: int, player: String) -> Dictionary:
			return LifeMessage.item_action(id, player, action, item_id, 1)
	)


## Gives one piece of the selected item to the resident close by.
func _give(items: Array) -> void:
	_clamp_selection()
	var who: String = gift_to.call()
	var entry := items[selected] as Dictionary
	if who.is_empty() or int(entry.get("geschenk", 0)) <= 0:
		_note = "Kein Geschenk" if not who.is_empty() else "Dafür muss jemand neben dir stehen"
		_refresh()
		return
	var item := str(entry["id"])
	requested.emit(
		func(id: int, player: String) -> Dictionary:
			return ResidentMessage.give(id, player, who, item)
	)


func _clamp_selection() -> void:
	if _state == null:
		selected = 0
		return
	var count: int = (_state.life.get("inventar", []) as Array).size()
	selected = clampi(selected, 0, maxi(0, count - 1))


func _refresh() -> void:
	if _state == null:
		return
	label.text = text_for(_state.life, tab, _state.cash, _state.bank, selected, _note)
	if _view.is_empty():
		return
	var tabs: Array = _view["tabs"]
	for i: int in tabs.size():
		NeonMenuStyle.set_lit(tabs[i] as Button, i == tab)
	InventoryHoloView.fill_spine(_view["spine"] as Dictionary, _state)
	_refresh_grid()
	_refresh_inspector()
	(_view["note"] as Label).text = _note


func _refresh_grid() -> void:
	var grid := _view["grid"] as GridContainer
	for c: Node in grid.get_children():
		c.queue_free()
	match tab:
		0:
			var items: Array = _state.life.get("inventar", [])
			if items.is_empty():
				grid.add_child(
					InventoryHoloView.info_tile("Rucksack leer", "", NeonPalette.UI_TEXT_DIM)
				)
				return
			for i: int in items.size():
				grid.add_child(
					InventoryHoloView.item_tile(
						items[i] as Dictionary, i == selected, _select_item.bind(i)
					)
				)
		1:
			_fill_list(grid, _state.life.get("immobilien", []), "Keine Immobilien", true)
		2:
			_fill_list(grid, _state.life.get("fahrzeuge", []), "Keine Fahrzeuge", false)
		_:
			var ruf: Dictionary = _state.life.get("ruf", {})
			var pairs := [
				["Bargeld", UiFormat.money(_state.cash), NeonPalette.NEON_YELLOW],
				["Bankkonto", UiFormat.money(_state.bank), NeonMenuStyle.heading_color],
				["Ansehen", str(int(ruf.get("ansehen", 0))), NeonPalette.NEON_GREEN],
				["Straßenruf", str(int(ruf.get("strassenruf", 0))), NeonPalette.NEON_PINK],
			]
			for p: Array in pairs:
				grid.add_child(InventoryHoloView.info_tile(p[0], p[1], p[2]))


func _select_item(idx: int) -> void:
	selected = idx
	_refresh()


func _fill_list(grid: GridContainer, list: Array, empty: String, estate: bool) -> void:
	if list.is_empty():
		grid.add_child(InventoryHoloView.info_tile(empty, "", NeonPalette.UI_TEXT_DIM))
		return
	for item: Variant in list:
		var e := item as Dictionary
		var sub := (
			"X %d · Z %d" % [int(e.get("x", 0)), int(e.get("z", 0))]
			if estate
			else WorkshopCars.name_of(StringName(str(e.get("modell", "?"))))
		)
		if not estate and int(e.get("akku_max", 0)) > 0:
			sub += " · Akku %d %%" % int(e.get("akku", 0))
		var col := NeonMenuStyle.heading_color if estate else NeonPalette.NEON_VIOLET
		var image := "" if estate else str(e.get("modell", ""))
		grid.add_child(
			InventoryHoloView.info_tile(InventoryText.label(e.get("typ", "?")), sub, col, image)
		)


func _refresh_inspector() -> void:
	var ins: Dictionary = _view["inspector"]
	var acts := ins["actions"] as VBoxContainer
	for c: Node in acts.get_children():
		c.queue_free()
	var items: Array = _state.life.get("inventar", [])
	if tab != 0 or items.is_empty():
		(ins["cat"] as Label).text = TABS[tab]
		(ins["title"] as Label).text = "Übersicht"
		(ins["thumb"] as ItemThumb).visible = false
		(ins["details"] as Label).text = "Wähle links einen Eintrag."
		return
	var entry := items[selected] as Dictionary
	var id := str(entry.get("id", ""))
	var cat := ItemThumb.category_of(id, str(entry.get("nutzen", "")))
	(ins["cat"] as Label).text = ItemThumb.category_label(cat)
	(ins["cat"] as Label).add_theme_color_override("font_color", ItemThumb.category_color(cat))
	(ins["title"] as Label).text = str(entry.get("name", id))
	var thumb := ins["thumb"] as ItemThumb
	thumb.visible = true
	thumb.set_item(id)
	var price := int(entry.get("preis", 0))
	var lines := ["Anzahl: %d" % int(entry.get("anzahl", 1))]
	lines.append("Verkauf: %s" % (UiFormat.money(price) if price > 0 else "Auftragsgegenstand"))
	(ins["details"] as Label).text = "\n".join(lines)
	var use := str(USE_VERBS.get(str(entry.get("nutzen", "")), ""))
	if not use.is_empty():
		var take := NeonMenuStyle.icon_button(&"check", use + " [Enter]", true)
		take.pressed.connect(func() -> void: _emit_item_action("benutzen", items))
		acts.add_child(take)
	if int(entry.get("geschenk", 0)) > 0:
		var give := NeonMenuStyle.icon_button(&"user", "Verschenken [G]", false)
		give.pressed.connect(func() -> void: _give(items))
		acts.add_child(give)
	if price > 0:
		var sell := NeonMenuStyle.icon_button(&"coins", "1× Verkaufen", true)
		sell.pressed.connect(func() -> void: _emit_item_action("verkaufen", items))
		acts.add_child(sell)
	var drop := NeonMenuStyle.icon_button(&"trash", "Wegwerfen", false)
	drop.pressed.connect(func() -> void: _emit_item_action("wegwerfen", items))
	acts.add_child(drop)


## Text snapshot for unit tests and legacy text readers.
static func text_for(
	life: Dictionary,
	shown_tab: int = 0,
	cash: int = 0,
	bank: int = 0,
	cursor: int = 0,
	note: String = ""
) -> String:
	var head := "‹ %s › %d/%d  [Tab]" % [TABS[shown_tab], shown_tab + 1, TABS.size()]
	var lines := ["INVENTAR  [I]", head]
	var body: Array = []
	match shown_tab:
		0:
			body = InventoryText.items(life.get("inventar", []), cursor)
		1:
			body = InventoryText.estates(life.get("immobilien", []))
		2:
			body = InventoryText.vehicles(life.get("fahrzeuge", []))
		_:
			body = InventoryText.money(life, cash, bank)
	lines.append_array(body if not body.is_empty() else [EMPTY])
	if shown_tab == 0 and not (life.get("inventar", []) as Array).is_empty():
		lines.append("[↑/↓] wählen · [V] verkaufen · [Entf] wegwerfen")
	if not note.is_empty():
		lines.append("! " + note)
	return "\n".join(lines)
