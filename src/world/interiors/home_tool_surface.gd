class_name HomeToolSurface
extends HomeTool
## Tapeten & Böden: hovering a card shows the wallpaper or floor in the room right away,
## the price stands in the status line; a click on the card buys it.

var _hover := ""
var _verdict: Dictionary = {}


func exit() -> void:
	hover_item("")


func _surface(id: String) -> Dictionary:
	for raw: Variant in HomeRules.catalog().get("oberflaechen", []):
		if str((raw as Dictionary).get("id", "")) == id:
			return raw as Dictionary
	return {}


func hover_item(key: String) -> void:
	_hover = key
	var wall_id := str(ctx.state.get("wand", ""))
	var floor_id := str(ctx.state.get("boden", ""))
	var s := _surface(key)
	if str(s.get("art", "")) == "wand":
		wall_id = key
	elif str(s.get("art", "")) == "boden":
		floor_id = key
	_verdict = {} if key.is_empty() else ctx.check([{"art": "oberflaeche", "oberflaeche": key}])
	HomeFurnishing.preview_surfaces(ctx.room, wall_id, floor_id)
	ctx.cam.refresh_cut()
	ctx.hint_changed.emit()


func choose(key: String) -> void:
	var s := _surface(key)
	if s.is_empty():
		return
	var art := str(s.get("art", ""))
	if str(ctx.state.get(art, "")) == key:
		ctx.dock.toast("Ist schon drin")
		return
	var verdict := ctx.check([{"art": "oberflaeche", "oberflaeche": key}])
	if not str(verdict.get("fehler", "")).is_empty():
		ctx.dock.toast(str(verdict["fehler"]), true)
		ctx.visuals.deny()
		return
	ctx.send(
		{"art": "oberflaeche", "oberflaeche": key},
		{"art": "zuruecknehmen", "ziel": "oberflaeche:" + art}
	)
	ctx.visuals.pulse(Vector3(0.0, HomeEditorSnap.FLOOR_Y, 0.0))


func refresh() -> void:
	if not _hover.is_empty():
		hover_item(_hover)


func reason() -> String:
	return str(_verdict.get("fehler", ""))


func step() -> StringName:
	return &"flaeche"


func cost() -> int:
	return int(_verdict.get("kosten", 0))
