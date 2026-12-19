class_name OrderPanel
extends HudCard
## Key J: diegetic Nivo-Glass hologram for NPC orders beside the player character.
## Clickable offer cards and action buttons plus full keyboard (1–9, Enter, Backspace, Esc)
## and gamepad support via [PadHud].

signal requested(build: Callable)

const KEY := KEY_J
const TITLE := "AUFTRÄGE  [J]"

var _life: Dictionary = {}
var _note := ""
var _list: VBoxContainer
var _note_lbl: Label


func _init() -> void:
	super("OrderPanel", 330.0, 60.0)
	add_to_group(MouseCapture.OVERLAY_GROUP)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	for c: Node in get_children():
		if c != label:
			c.visible = false
	_build_holo()


func _restyle() -> void:
	add_theme_stylebox_override("panel", StyleBoxEmpty.new())


func _build_holo() -> void:
	var holo := HoloFrame.new("OrderHolo", 0.34)
	add_child(holo)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 5)
	holo.body.add_child(head)
	head.add_child(HudParts.icon(&"orders", NeonMenuStyle.heading_color, 11.0))
	var title := InventoryHoloView._lbl(head, "Aufträge", 9, NeonPalette.MOON, true)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(KeyCap.cap("J", 6))
	var close := NeonMenuStyle.icon_button(&"close", "", false)
	close.custom_minimum_size = Vector2(16.0, 15.0)
	close.pressed.connect(func() -> void: visible = false)
	head.add_child(close)
	holo.body.add_child(NeonMenuStyle.divider())
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	holo.body.add_child(scroll)
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 4)
	scroll.add_child(_list)
	_note_lbl = InventoryHoloView._lbl(holo.body, "", 6, NeonPalette.NEON_ORANGE)
	var hints := HintBar.new(6, 7)
	hints.set_hints(
		[["1–9", "Annehmen"], ["Enter", "Abgeben"], ["⌫", "Aufgeben"], ["Esc", "Schließen"]],
		[["Steuerkreuz", "Annehmen"], ["A", "Abgeben"], ["X", "Aufgeben"], ["B", "Schließen"]]
	)
	holo.body.add_child(hints)


func show_state(state: ClientState) -> void:
	_life = state.life
	_note = ""
	_refresh()


func show_refusal(_code: String, text: String) -> void:
	_note = text
	_refresh()


func _refresh() -> void:
	label.text = text_for(_life, _note)
	if _list == null:
		return
	for c: Node in _list.get_children():
		c.queue_free()
	_note_lbl.text = _note
	var taken: Variant = _life.get("npc_auftrag")
	var offer: Array = _life.get("npc_angebot", [])
	if taken is Dictionary:
		_build_taken(taken as Dictionary, offer)
		return
	if offer.is_empty():
		_list.add_child(
			InventoryHoloView.info_tile(
				"Keine offenen Aufträge",
				"Niemand hat gerade etwas für dich.",
				NeonPalette.UI_TEXT_DIM
			)
		)
		return
	for i: int in mini(offer.size(), 9):
		_build_offer(i, offer[i] as Dictionary)


func _build_taken(taken: Dictionary, offer: Array) -> void:
	var def := _def(offer, str(taken.get("id", "")))
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", HoloFrame.tile_card(NeonPalette.NEON_CYAN, true, 6.0))
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 4)
	card.add_child(col)
	InventoryHoloView._lbl(col, str(taken.get("titel", "?")), 8, NeonPalette.MOON, true)
	var desc := InventoryHoloView._lbl(col, str(def.get("text", "")), 6, NeonPalette.UI_TEXT)
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var req := (
		"Bringen: %s · %s"
		% [_items(def.get("braucht", [])), UiFormat.money(int(def.get("lohn", 0)))]
	)
	InventoryHoloView._lbl(col, req, 6, NeonPalette.NEON_YELLOW, true, true)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 5)
	col.add_child(row)
	var done := NeonMenuStyle.icon_button(&"check", "Abgeben", true)
	done.pressed.connect(_emit_order.bind("abgeben", ""))
	row.add_child(done)
	var give_up := NeonMenuStyle.icon_button(&"close", "Aufgeben", false)
	give_up.pressed.connect(_emit_order.bind("abbrechen", ""))
	row.add_child(give_up)
	_list.add_child(card)


func _build_offer(i: int, def: Dictionary) -> void:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size.y = 30.0
	b.add_theme_stylebox_override(
		"normal", HoloFrame.tile_card(NeonPalette.NEON_VIOLET, false, 4.0)
	)
	b.add_theme_stylebox_override("hover", HoloFrame.tile_card(NeonPalette.NEON_CYAN, true, 4.0))
	b.add_theme_stylebox_override("pressed", HoloFrame.tile_card(NeonPalette.NEON_CYAN, true, 4.0))
	b.pressed.connect(_emit_order.bind("annehmen", str(def.get("id", ""))))
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 4)
	row.add_theme_constant_override("separation", 6)
	b.add_child(row)
	row.add_child(KeyCap.cap(str(i + 1), 6))
	var t := InventoryHoloView._lbl(row, str(def.get("titel", "?")), 7, NeonPalette.MOON, true)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	InventoryHoloView._lbl(
		row, UiFormat.money(int(def.get("lohn", 0))), 7, NeonPalette.NEON_YELLOW, true, true
	)
	_list.add_child(b)


func _emit_order(action: String, order_id: String) -> void:
	requested.emit(
		func(id: int, player: String) -> Dictionary:
			return LifeMessage.npc_order(id, player, action, order_id)
	)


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
	var action := action_for(event, _life)
	if action.is_empty():
		return
	get_viewport().set_input_as_handled()
	_emit_order(action[0], action[1])


static func action_for(event: InputEvent, life: Dictionary) -> Array:
	var taken := life.get("npc_auftrag") is Dictionary
	if taken and HudCard.pressed(event, KEY_ENTER):
		return ["abgeben", ""]
	if taken and HudCard.pressed(event, KEY_BACKSPACE):
		return ["abbrechen", ""]
	var n := HudCard.digit(event)
	var offer: Array = life.get("npc_angebot", [])
	if taken or n == 0 or n > offer.size():
		return []
	return ["annehmen", str((offer[n - 1] as Dictionary).get("id", ""))]


static func text_for(life: Dictionary, note: String) -> String:
	var lines := [TITLE]
	var taken: Variant = life.get("npc_auftrag")
	var offer: Array = life.get("npc_angebot", [])
	if taken is Dictionary:
		var def := _def(offer, str(taken.get("id", "")))
		lines.append("> %s" % taken.get("titel", "?"))
		lines.append("  " + str(def.get("text", "")))
		lines.append(
			(
				"  Bringen: %s · %s"
				% [_items(def.get("braucht", [])), UiFormat.money(int(def.get("lohn", 0)))]
			)
		)
		lines.append("  [Enter] abgeben  [⌫] aufgeben")
	else:
		for i: int in mini(offer.size(), 9):
			var def := offer[i] as Dictionary
			lines.append(
				(
					"%d %s · %s"
					% [i + 1, def.get("titel", "?"), UiFormat.money(int(def.get("lohn", 0)))]
				)
			)
		if offer.is_empty():
			lines.append("Niemand hat gerade etwas für dich.")
	if not note.is_empty():
		lines.append("! " + note)
	return "\n".join(lines)


static func _def(offer: Array, id: String) -> Dictionary:
	for def: Variant in offer:
		if str((def as Dictionary).get("id", "")) == id:
			return def
	return {}


static func _items(list: Variant) -> String:
	var parts := []
	for item: Variant in list if list is Array else []:
		var entry := item as Dictionary
		var title := str(entry.get("name", entry.get("id", "?")))
		parts.append("%d× %s" % [int(entry.get("anzahl", 0)), title])
	return ", ".join(parts)
