class_name PetPanel
extends Control
## The pet screen: own pets with hunger and affection, actions (pet, feed, take along, leave at
## home, rename, give away) and the adoption (kind, fur, name, fee). Works on its own: the
## apartment opens it ([PetHome]), a shop can call [method open]. Mouse, keys and pad.

## A request for the server: (request id, player id) -> message.
signal requested(build: Callable)
signal closed

const WIDTH := 400.0
## Upper edge relative to the screen centre (UI pixels of the 640 × 360 grid).
const TOP := -170.0
const FOOD := "tierfutter"
const TREAT := "leckerli"

var _state: ClientState = null
var _selected := ""
var _kind := 0
var _fur := 0
var _give_away := ""
var _list: VBoxContainer
var _note: Label
var _adopt_name: LineEdit
var _rename: LineEdit


func _init() -> void:
	name = "Tierpanel"
	theme = UiTheme.build(true)
	visible = false
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	add_to_group(MouseCapture.OVERLAY_GROUP)
	add_to_group(EscapeChain.GROUP)
	var dim := ColorRect.new()
	dim.color = Color(NeonPalette.NIGHT_SKY, 0.60)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)
	var panel := PanelContainer.new()
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.custom_minimum_size = Vector2(WIDTH, 0)
	panel.offset_left = -WIDTH * 0.5
	panel.offset_right = WIDTH * 0.5
	panel.offset_top = TOP
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.add_theme_stylebox_override("panel", NeonMenuStyle.panel(8.0))
	add_child(panel)
	NeonMenuStyle.glass_panel(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	panel.add_child(box)
	_list = VBoxContainer.new()
	_list.add_theme_constant_override("separation", 3)
	box.add_child(_list)
	_note = NeonGlassStyle.lbl(box, "", 7, NeonPalette.NEON_ORANGE)
	_adopt_name = _edit("Name des neuen Tiers")
	_rename = _edit("Neuer Name")
	var hints := HintBar.new(6, 7)
	hints.set_hints(
		[["Enter", "Wählen"], ["Esc", "Schließen"]], [["A", "Wählen"], ["B", "Schließen"]]
	)
	box.add_child(hints)


## Last state of the server; refreshes an open screen.
func show_state(state: ClientState) -> void:
	_state = state
	if visible:
		_note.text = ""
		_rebuild()


## A refusal of the server, shown under the list.
func show_refusal(code: String, text: String) -> void:
	if visible and code == PetDesk.ERR_PET:
		_note.text = text


## Opens the screen, on pet [param pet_id] if given.
func open(pet_id: String = "") -> void:
	_selected = pet_id
	_give_away = ""
	_note.text = ""
	visible = true
	_rebuild()


func close() -> void:
	if not visible:
		return
	visible = false
	closed.emit()


## Esc / pad B while open: closes ([EscapeChain]).
func escape_close() -> bool:
	if not visible:
		return false
	close()
	return true


func _unhandled_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		close()


## The pets of the last state with settled needs ({liste, max}).
func pets() -> Dictionary:
	return PetRules.view(_state.pets if _state != null else {})


func _rebuild() -> void:
	var focus := get_viewport().gui_get_focus_owner() if is_inside_tree() else null
	var focus_key := str(focus.get_meta("key", "")) if focus != null else ""
	for edit: LineEdit in [_adopt_name, _rename]:
		if edit.get_parent() != null:
			edit.get_parent().remove_child(edit)
	for child: Node in _list.get_children():
		_list.remove_child(child)
		child.queue_free()
	var cash := _state.cash if _state != null else 0
	NeonGlassStyle.lbl(_list, "Tiere  ·  %s" % UiFormat.money(cash), 9, NeonPalette.MOON, true)
	var view := pets()
	for pet: Variant in view.get("liste", []):
		_pet_rows(pet as Dictionary)
	if (view.get("liste", []) as Array).size() < int(view.get("max", 0)):
		_adoption_rows()
	_button(_list, "Schließen", "schliessen", close)
	_refocus(focus_key)


func _pet_rows(pet: Dictionary) -> void:
	var id := str(pet["id"])
	_button(_list, PetTexts.pet_line(pet), "tier:" + id, func() -> void: _pick(id))
	if id != _selected:
		return
	NeonGlassStyle.lbl(_list, PetTexts.needs_line(pet), 7, NeonPalette.UI_TEXT_DIM, false, true)
	var row := HBoxContainer.new()
	_list.add_child(row)
	var life := _state.life if _state != null else {}
	_button(row, "Streicheln", "streicheln", func() -> void: _act("streicheln", id))
	var food := "Futter (%d)" % PetTexts.count(life, FOOD)
	_button(row, food, "futter", func() -> void: _act("fuettern", id, {"gegenstand": FOOD}))
	var treat := "Leckerli (%d)" % PetTexts.count(life, TREAT)
	_button(row, treat, "leckerli", func() -> void: _act("fuettern", id, {"gegenstand": TREAT}))
	if str(pet.get("ort", "")) == "dabei":
		_button(row, "Dalassen", "ort", func() -> void: _act("dalassen", id))
	else:
		_button(row, "Mitnehmen", "ort", func() -> void: _act("mitnehmen", id))
	var give := "Wirklich abgeben?" if _give_away == id else "Abgeben"
	_button(row, give, "abgeben", func() -> void: _give(id))
	var names := HBoxContainer.new()
	_list.add_child(names)
	names.add_child(_rename)
	var rename := func() -> void: _act("umbenennen", id, {"name": _rename.text.strip_edges()})
	_button(names, "Umbenennen", "umbenennen", rename)


func _adoption_rows() -> void:
	var kinds := PetRules.kinds()
	if kinds.is_empty():
		return
	_kind = posmod(_kind, kinds.size())
	var kind: Dictionary = kinds[_kind]
	var furs: Array = kind.get("felle", [])
	_fur = posmod(_fur, maxi(furs.size(), 1))
	NeonGlassStyle.lbl(_list, "ADOPTIEREN", 8, NeonPalette.NEON_YELLOW, true)
	var row := HBoxContainer.new()
	_list.add_child(row)
	_button(row, "‹ %s ›" % PetTexts.kind_line(kind), "art", func() -> void: _cycle(1, 0))
	var fur := "Fell: %s" % str(furs[_fur]) if not furs.is_empty() else "Fell"
	_button(row, fur, "fell", func() -> void: _cycle(0, 1))
	var names := HBoxContainer.new()
	_list.add_child(names)
	names.add_child(_adopt_name)
	var adopt := func() -> void:
		var wish := {"art": kind["id"], "fell": _fur, "name": _adopt_name.text.strip_edges()}
		_act("adoptieren", "", wish)
	_button(names, "Adoptieren", "adoptieren", adopt)


func _pick(id: String) -> void:
	_selected = "" if _selected == id else id
	_give_away = ""
	_rebuild()


func _cycle(kind_step: int, fur_step: int) -> void:
	_kind += kind_step
	_fur = 0 if kind_step != 0 else _fur + fur_step
	_rebuild()


func _give(id: String) -> void:
	if _give_away != id:
		_give_away = id
		_rebuild()
		return
	_give_away = ""
	_selected = ""
	_act("abgeben", id)


func _act(action: String, pet: String, wish: Dictionary = {}) -> void:
	_note.text = ""
	requested.emit(
		func(id: int, player: String) -> Dictionary:
			return PetMessage.act(id, player, action, pet, wish)
	)


func _edit(hint: String) -> LineEdit:
	var edit := LineEdit.new()
	edit.placeholder_text = hint
	edit.max_length = 16
	edit.custom_minimum_size = Vector2(140, 0)
	edit.set_meta("key", hint)
	return edit


func _button(parent: Node, text: String, key: String, action: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.set_meta("key", key)
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.pressed.connect(action)
	parent.add_child(b)
	return b


func _refocus(key: String) -> void:
	var first: Control = null
	for node: Node in _list.find_children("*", "Control", true, false):
		var c := node as Control
		if c.focus_mode == Control.FOCUS_NONE or not c.has_meta("key"):
			continue
		if first == null:
			first = c
		if str(c.get_meta("key")) == key:
			c.grab_focus.call_deferred()
			return
	if first != null and is_inside_tree():
		first.grab_focus.call_deferred()
