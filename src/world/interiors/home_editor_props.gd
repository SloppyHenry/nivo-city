class_name HomeEditorProps
extends RefCounted
## Contents of the properties panel of the apartment editor: name, price and sell value
## (from the Rust rules), size, place, colour and neon swatches, and the actions.
## [param cb] holds the callbacks: turn, duplicate, store, sell, color(farbe), picture(motiv),
## deselect.


## Opens the panel for the current selection (or closes it without one).
static func show(ctx: HomeEditorCtx, cb: Dictionary) -> void:
	ctx.dock.value_panel.show_value(ctx.state.get("wohnwert", {}))
	ctx.dock.template_panel.show_for(ctx)
	ctx.dock.mood_panel.show_for(ctx)
	ctx.dock.collection_panel.show_for(ctx)
	ctx.dock.photo.ctx = ctx
	var panel := ctx.dock.props
	if not ctx.wall_uid.is_empty():
		_wall(ctx, panel, cb)
	elif ctx.selection.size() == 1:
		_piece(ctx, panel, cb)
	elif ctx.selection.size() > 1:
		_group(ctx, panel, cb)
	else:
		panel.close()


static func _piece(ctx: HomeEditorCtx, panel: BuildPropsPanel, cb: Dictionary) -> void:
	var p := ctx.piece(ctx.selection[0])
	var teil := str(p.get("teil", ""))
	var def := ctx.def_of(teil)
	var refund := int(
		ctx.check(HomeEditorPick.sell_actions(ctx, ctx.selection)).get("erstattung", 0)
	)
	var size := (
		"%.2f × %.2f × %.2f m"
		% [
			float(def.get("breite", 0.0)),
			float(def.get("tiefe", 0.0)),
			float(def.get("hoehe", 0.0))
		]
	)
	var rows: Array = [
		["Preis", _cr(int(def.get("preis", 0)))],
		["Verkauf", _cr(refund)],
		["Im Lager", str(HomeEditorItems.stock.get(teil, 0))],
		["Maße", size.replace(".", ",")],
		["Ort", _place(ctx, p)],
	]
	var colors := HomeEditorColors.build(teil, str(p.get("farbe", "standard")), cb["color"])
	var pictures := HomeEditorPictures.build(teil, str(p.get("motiv", "")), cb["picture"])
	if pictures != null:
		colors.add_child(pictures)
		colors.move_child(pictures, 0)
	var acts: Array = [
		["Drehen (R)", cb["turn"]],
		["Duplizieren (Strg+D)", cb["duplicate"]],
		["Einlagern (L)", cb["store"]],
		["Verkaufen (Entf)", cb["sell"]],
	]
	if not str(p.get("wand", "")).is_empty():
		acts.remove_at(0)
	panel.open(str(def.get("name", teil)), rows, acts, colors)


static func _group(ctx: HomeEditorCtx, panel: BuildPropsPanel, cb: Dictionary) -> void:
	var worth := 0
	for uid: String in ctx.selection:
		worth += ctx.price_of(str(ctx.piece(uid).get("teil", "")))
	var refund := int(
		ctx.check(HomeEditorPick.sell_actions(ctx, ctx.selection)).get("erstattung", 0)
	)
	var rows: Array = [
		["Teile", str(ctx.selection.size())],
		["Neupreis", _cr(worth)],
		["Verkauf", _cr(refund)],
	]
	var acts: Array = [
		["Einlagern (L)", cb["store"]],
		["Verkaufen (Entf)", cb["sell"]],
		["Abwählen (Esc)", cb["deselect"]],
	]
	panel.open("%d Teile" % ctx.selection.size(), rows, acts)


static func _wall(ctx: HomeEditorCtx, panel: BuildPropsPanel, cb: Dictionary) -> void:
	var w := HomeEditorPick.wall(ctx, ctx.wall_uid)
	if w.is_empty():
		panel.close()
		return
	var len_m := Vector2(float(w["x0"]), float(w["z0"])).distance_to(
		Vector2(float(w["x1"]), float(w["z1"]))
	)
	var names := {"voll": "Wand", "halb": "Halbhohe Wand", "tuer": "Tür", "fenster": "Fenster"}
	var refund := int(
		ctx.check([{"art": "wand_entfernen", "uid": ctx.wall_uid}]).get("erstattung", 0)
	)
	var rows: Array = [["Länge", ("%.2f m" % len_m).replace(".", ",")], ["Abriss", _cr(refund)]]
	panel.open(
		str(names.get(str(w.get("art", "")), "Wand")), rows, [["Abreißen (Entf)", cb["sell"]]]
	)


static func _place(ctx: HomeEditorCtx, p: Dictionary) -> String:
	var auf := str(p.get("auf", ""))
	if not auf.is_empty():
		var carrier := ctx.def_of(str(ctx.piece(auf).get("teil", "")))
		return "auf %s" % str(carrier.get("name", "Möbel"))
	if HomeCeiling.is_hung(str(p.get("teil", ""))):
		return "Decke"
	return "an der Wand" if not str(p.get("wand", "")).is_empty() else "Boden"


static func _cr(n: int) -> String:
	return UiFormat.money(n)
