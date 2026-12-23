class_name HomeEditorDeals
extends RefCounted
## Steps of the furnishing editor that sell, store or repaint: they build the actions and
## their counter actions (undo), [HomeEditor] sends them.


## Selling (`entfernen`) or storing (`einlagern`) pieces with what stands on them:
## `[acts, undos]`; undo takes each deal back ("zuruecknehmen" of exactly that piece).
static func pieces(ctx: HomeEditorCtx, uids: Array[String], art: String) -> Array:
	var acts: Array = []
	var undos: Array = []
	for uid: String in HomeEditorPick.heads(ctx, uids):
		acts.append({"art": art, "uid": uid})
		undos.push_front({"art": "zuruecknehmen", "ziel": uid})
		HomeEditorFx.dissolve(ctx, uid)
	return [acts, undos]


## Takes the selected interior wall away (70 % back; undo builds it again at that money).
static func wall(ctx: HomeEditorCtx) -> Array:
	var w := ctx.wall_uid
	if w.is_empty():
		return [[], []]
	ctx.visuals.pulse(HomeEditorFx.wall_mid(ctx, w), true)
	return [[{"art": "wand_entfernen", "uid": w}], [{"art": "zuruecknehmen", "ziel": w}]]


## Repaints the one selected piece (free).
static func recolor(ctx: HomeEditorCtx, farbe: String) -> Array:
	if ctx.selection.size() != 1:
		return [[], []]
	var p := ctx.piece(ctx.selection[0])
	var a := HomeEditorCtx.move_action(p)
	a["farbe"] = farbe
	a["auf"] = str(p.get("auf", ""))
	return [[a], [HomeEditorCtx.move_action(p)]]


## Hangs picture [param motiv] into the one selected frame (free).
static func picture(ctx: HomeEditorCtx, motiv: String) -> Array:
	if ctx.selection.size() != 1:
		return [[], []]
	var p := ctx.piece(ctx.selection[0])
	var a := {"art": "motiv", "uid": str(p["uid"]), "motiv": motiv}
	var back := a.duplicate()
	back["motiv"] = str(p.get("motiv", ""))
	return [[a], [back]]
