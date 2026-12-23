class_name HomeToolSurface
extends HomeTool
## Tapeten, Böden & Decken: hovering a card shows it in the whole home. A click on the card
## takes it; the room or wall under the pointer then shows it with its price and a click buys
## it. Umschalt papers every wall of the room, the bar ([HomeAreaBar]) sets the scope for good.

var _hover := ""
## Chosen surface ("" = none) and its kind.
var _id := ""
var _art := ""
var _areas: Dictionary = {}
## Area under the pointer and what buying there would do.
var _spot: Dictionary = {}
var _verdict: Dictionary = {}
var _shown := ""
var _shift := false
var _screen := Vector2.ZERO
var _ceilings: HomeCeilingPlan


func enter(_item: String) -> void:
	_areas = HomeRules.surface_areas(ctx.state)


func exit() -> void:
	_id = ""
	_art = ""
	_hover = ""
	_reset()


func _reset() -> void:
	_spot = {}
	_verdict = {}
	_shown = ""
	ctx.visuals.marks.set_label("", Vector3.ZERO)
	_show(ctx.state)


static func kind_of(id: String) -> String:
	for raw: Variant in HomeRules.catalog().get("oberflaechen", []):
		if str((raw as Dictionary).get("id", "")) == id:
			return str((raw as Dictionary).get("art", ""))
	return ""


## Shows the surfaces [param look] ({wand, boden, decke, flaechen}) in the room.
func _show(look: Dictionary) -> void:
	var state := ctx.state.duplicate()
	state.merge(look, true)
	if not look.has("flaechen"):
		state.erase("flaechen")
	HomeFurnishing.preview_surfaces(ctx.room, state)
	ctx.cam.refresh_cut()
	var from_above := _art == "decke" or kind_of(_hover) == "decke"
	if from_above:
		if _ceilings == null:
			_ceilings = HomeCeilingPlan.new()
			ctx.visuals.add_child(_ceilings)
		_ceilings.show_rooms(_areas, state, HomeEditorSnap.FLOOR_Y + ctx.room_h)
	elif _ceilings != null:
		_ceilings.clear()


func hover_item(key: String) -> void:
	_hover = key
	_reset()
	if not key.is_empty():
		var act := {"art": "oberflaeche", "oberflaeche": key}
		_verdict = ctx.check([act])
		if str(_verdict.get("fehler", "")).is_empty():
			_show(_verdict.get("flaechen", ctx.state) as Dictionary)
	ctx.hint_changed.emit()


func choose(key: String) -> void:
	_art = kind_of(key)
	if _art.is_empty():
		return
	_id = key
	_hover = ""
	_reset()
	ctx.dock.mark_item(key)
	ctx.hint_changed.emit()


func _scope() -> String:
	var s := ctx.dock.area_bar.scope
	return "raum" if s == "teil" and _shift else s


## Target of the action for the area under the pointer ("" = the whole home).
func _target() -> String:
	var nr := int(_spot.get("raum", -1))
	match _scope():
		"alles":
			return ""
		"raum" when nr >= 0:
			return "%s:r%d" % [_art, nr]
	return str(_spot.get("key", ""))


func motion(screen: Vector2) -> void:
	_screen = screen
	if _id.is_empty():
		return
	_shift = Input.is_key_pressed(KEY_SHIFT)
	_point()


func _point() -> void:
	_spot = HomeAreaPick.at(ctx, _areas, _art, _screen)
	if _spot.is_empty():
		if not _shown.is_empty():
			_reset()
			ctx.hint_changed.emit()
		return
	var wanted := "%s|%s|%s" % [_id, _scope(), _target()]
	if wanted != _shown:
		_shown = wanted
		_verdict = ctx.check([_action()])
		var ok := reason().is_empty()
		_show((_verdict.get("flaechen", ctx.state) if ok else ctx.state) as Dictionary)
		ctx.hint_changed.emit()
	var col := NeonPalette.MOON if reason().is_empty() else NeonPalette.SIGNAL_RED
	ctx.visuals.marks.set_label(_label(), _spot["at"] as Vector3, col)


func _label() -> String:
	var where := str(_spot.get("name", ""))
	match _scope():
		"alles":
			where = "Ganze Wohnung"
		"raum" when _art == "wand" and not where.is_empty():
			where = "Alle Wände · " + where
		_ when _art == "wand":
			where = "Wand" if where.is_empty() else "Wand · " + where
	if not reason().is_empty():
		return where + " · " + reason()
	return where + " · " + (UiFormat.money(cost()) if _changes() else "ist schon so")


func _action() -> Dictionary:
	var act := {"art": "oberflaeche", "oberflaeche": _id}
	if not _target().is_empty():
		act["ziel"] = _target()
	return act


## Whether buying here changes anything.
func _changes() -> bool:
	var look := _verdict.get("flaechen", {}) as Dictionary
	for key: String in ["wand", "boden", "decke"]:
		if str(look.get(key, "")) != str(ctx.state.get(key, "")):
			return true
	return look.get("flaechen", {}) != ctx.state.get("flaechen", {})


func press(screen: Vector2, shift: bool, _alt: bool) -> void:
	if _id.is_empty():
		ctx.dock.toast("Erst unten eine Karte wählen")
		return
	_screen = screen
	_shift = shift
	_point()
	if _spot.is_empty():
		return
	if not reason().is_empty():
		ctx.dock.toast(reason(), true)
		ctx.visuals.deny()
	elif not _changes():
		ctx.dock.toast("Ist schon drin")
	else:
		var target := _target() if not _target().is_empty() else _art
		ctx.send(_action(), {"art": "zuruecknehmen", "ziel": "oberflaeche:" + target})
		var at := _spot["at"] as Vector3
		ctx.visuals.pulse(Vector3(at.x, HomeEditorSnap.FLOOR_Y, at.z))


func double_click(screen: Vector2) -> void:
	press(screen, Input.is_key_pressed(KEY_SHIFT), false)


func cancel() -> bool:
	if _id.is_empty():
		return false
	exit()
	ctx.dock.mark_item("")
	ctx.hint_changed.emit()
	return true


func refresh() -> void:
	_areas = HomeRules.surface_areas(ctx.state)
	_shown = ""
	if not _hover.is_empty():
		hover_item(_hover)
	elif not _id.is_empty():
		_show(ctx.state)
		_point()


func reason() -> String:
	return str(_verdict.get("fehler", ""))


func step() -> StringName:
	return &"flaeche" if _id.is_empty() else &"flaeche_on"


func cost() -> int:
	return int(_verdict.get("kosten", 0))
