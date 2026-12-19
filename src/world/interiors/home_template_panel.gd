class_name HomeTemplatePanel
extends PanelContainer
## Templates in the furnishing editor: a pill "Vorlagen" in the top bar opens a panel with
## "Als Vorlage speichern", the own templates (check what is missing, apply and buy the rest,
## delete) and the style packages (buy into the storage, apply). The server's rules
## (`einrichtung_vorlage.rs`) do everything; the last report shows what was missing.

const WIDTH := 170.0

var pill: Button
var _col := VBoxContainer.new()
var _ctx: HomeEditorCtx


func attach(root: Control, row: HBoxContainer, before: int) -> void:
	pill = BuildDockLayout.pill(&"folder", "Vorlagen", false, toggle)
	pill.name = "Vorlagen"
	pill.tooltip_text = "Einrichtung als Vorlage speichern, anwenden, Stil-Pakete"
	row.add_child(pill)
	row.move_child(pill, before)
	name = "VorlagenPanel"
	add_theme_stylebox_override("panel", NeonMenuStyle.panel(5.0))
	NeonMenuStyle.glass_panel(self)
	set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	offset_left = -WIDTH * 0.5 + 60.0
	offset_right = WIDTH * 0.5 + 60.0
	offset_top = BuildDockLayout.SIDE_TOP
	visible = false
	_col.add_theme_constant_override("separation", 2)
	add_child(_col)
	root.add_child(self)


func toggle() -> void:
	visible = not visible
	NeonMenuStyle.set_lit(pill, visible)
	if visible and _ctx != null:
		show_for(_ctx)


## Rebuilds the list from the editor's state (`vorlagen`, `bericht`) and the packages.
func show_for(ctx: HomeEditorCtx) -> void:
	_ctx = ctx
	if not visible:
		return
	for c: Node in _col.get_children():
		c.queue_free()
	var own: Array = ctx.state.get("vorlagen", [])
	var save_name := "Vorlage %d" % (own.size() + 1)
	_button("Als „%s“ speichern" % save_name, {"art": "vorlage_speichern", "name": save_name})
	for v: Dictionary in own:
		var n := str(v["name"])
		var from := "" if str(v.get("von", "")).is_empty() else " (geteilt)"
		_label(n + from, NeonPalette.MOON)
		var row := _row()
		_button("Prüfen", {"art": "vorlage_anwenden", "name": n, "probe": true}, row)
		_button("Anwenden", {"art": "vorlage_anwenden", "name": n, "kaufen": true}, row)
		_button("Löschen", {"art": "vorlage_loeschen", "name": n}, row)
	_label("Stil-Pakete (−10 %)", NeonPalette.UI_TEXT_DIM)
	for p: Dictionary in HomeRules.offers().get("pakete", []):
		_label(
			"%s · %s CR" % [p["name"], NeonGlassStyle.format_num(int(p["preis"]))], NeonPalette.MOON
		)
		var row := _row()
		_button("Kaufen", {"art": "paket_kaufen", "paket": p["id"]}, row)
		_button("Anwenden", {"art": "vorlage_anwenden", "paket": p["id"], "kaufen": true}, row)
	_report(ctx.state.get("bericht"))


func _report(raw: Variant) -> void:
	if not raw is Dictionary or (raw as Dictionary).is_empty():
		return
	var r := raw as Dictionary
	var text := "Gesetzt %d (Lager %d, gekauft %d)" % [r["gesetzt"], r["aus_lager"], r["gekauft"]]
	_label(text, NeonPalette.NEON_GREEN)
	var missing: Array = r.get("fehlend", [])
	if not missing.is_empty():
		var names := missing.map(func(m: Dictionary) -> String: return str(m["teil"]))
		var price := int(r.get("fehlend_preis", 0))
		_label("Fehlt (%d CR): %s" % [price, ", ".join(names)], NeonPalette.NEON_ORANGE)
	var misfit: Array = r.get("passt_nicht", [])
	if not misfit.is_empty():
		_label("Passt nicht: " + ", ".join(misfit), NeonPalette.NEON_ORANGE)


func _row() -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 2)
	_col.add_child(row)
	return row


func _button(text: String, action: Dictionary, parent: Control = null) -> void:
	var b := BuildDockLayout.pill(&"", text, false, func() -> void: _ctx.send(action))
	(parent if parent != null else _col).add_child(b)


func _label(text: String, col: Color) -> void:
	var l := BuildDockLayout.label(_col, text, NeonMenuStyle.SIZE_SMALL, col)
	l.custom_minimum_size.x = WIDTH - 10.0
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
