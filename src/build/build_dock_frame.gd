class_name BuildDockFrame
extends RefCounted
## Places the areas of the map editor HUD ([BuildDockLayout] has the measures):
## top bar, tool rail, context bar, properties, status line and overview map.
## Callbacks come in as a Dictionary; the nodes [BuildDock] fills go back in one.

## The rail of the apartment editor sits this far above the middle.
const RAIL_RAISED := 32.0
## "Karte" menu: label, shortcut text, callback key in the Dictionary of [method top_bar].
const MAP_MENU: Array = [
	["Neue Karte …", "", "new"],
	["Öffnen …", "M", "open"],
	["Speichern", "Strg+S", "save"],
	["Speichern unter …", "", "save_as"],
	["Karte prüfen", "P", "check"],
	["Ältere Stände …", "", "versions"],
	["Karteneinstellungen …", "", "settings"],
	["Hier starten", "Umschalt+B", "here"],
	["Veröffentlichen …", "", "publish"],
	["KI-Verbindung an/aus", "", "live"],
	["Arbeitslicht / Spiellicht", "T", "daylight"],
	["Wetter im Editor", "", "weather"],
	["Ansicht …", "V", "views"],
]


## Top bar: logo, "Karte" menu, map name, undo/redo; "Vorschau" and "Spiel starten" right.
static func top_bar(root: Control, cb: Dictionary) -> Dictionary:
	var p := BuildDockLayout.panel(root, false)
	p.name = "LeisteOben"
	p.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	p.offset_left = BuildDockLayout.MARGIN
	p.offset_right = -BuildDockLayout.MARGIN
	p.offset_top = BuildDockLayout.MARGIN
	p.offset_bottom = BuildDockLayout.MARGIN + BuildDockLayout.TOP_H
	BuildDockLayout.slim(p, 2.0)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	p.add_child(row)
	BuildDockLayout.icon(row, &"skyline", 11.0, NeonMenuStyle.heading_color)
	BuildDockLayout.label(row, "NIVO CITY", NeonMenuStyle.SIZE_ROW, NeonPalette.MOON, true)
	var menu := _map_menu(cb)
	row.add_child(menu)
	var title := BuildDockLayout.label(row, "", NeonMenuStyle.SIZE_SMALL, NeonPalette.UI_TEXT_DIM)
	title.name = "Kartenname"
	title.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	BuildDockLayout.vline(row)
	var undo := BuildDockLayout.square(
		&"undo", "Rückgängig (Strg+Z)", false, cb["undo"] as Callable
	)
	row.add_child(undo)
	var redo := BuildDockLayout.square(
		&"redo", "Wiederherstellen (Strg+Y)", false, cb["redo"] as Callable
	)
	row.add_child(redo)
	BuildDockLayout.spacer(row)
	var prev := BuildDockLayout.pill(&"video", "Vorschau", false, cb["preview"] as Callable)
	prev.tooltip_text = "Vorschau an der Bearbeitungsstelle (F5) · Tab: Avatar oder Vogelperspektive"
	row.add_child(prev)
	var play := BuildDockLayout.pill(&"play", "Spiel starten", true, cb["play"] as Callable)
	play.tooltip_text = "Spielen (B)"
	row.add_child(play)
	var here := BuildDockLayout.pill(&"play", "Hier", false, cb["here"] as Callable)
	here.name = "HierStarten"
	here.tooltip_text = "Hier starten: Probefahrt unter der Kamera (Umschalt+B)"
	row.add_child(here)
	return {"menu": menu, "title": title, "undo": undo, "redo": redo}


## "Karte ▾" with a popup of [constant MAP_MENU].
static func _map_menu(cb: Dictionary) -> MenuButton:
	var m := MenuButton.new()
	m.name = "KarteMenue"
	m.text = "Karte ▾"
	m.flat = false
	m.focus_mode = Control.FOCUS_NONE
	m.custom_minimum_size.y = 13.0
	NeonMenuStyle.style_button(m)
	m.add_theme_font_size_override("font_size", NeonMenuStyle.SIZE_ROW)
	var pop := m.get_popup()
	pop.add_theme_font_size_override("font_size", NeonMenuStyle.SIZE_ROW)
	for i: int in MAP_MENU.size():
		var e: Array = MAP_MENU[i]
		var text := str(e[0]) if str(e[1]).is_empty() else "%s   (%s)" % [e[0], e[1]]
		pop.add_item(text, i)
	pop.id_pressed.connect(func(i: int) -> void: (cb[MAP_MENU[i][2]] as Callable).call())
	return m


## Left: the tool rail vertically centred in a narrow glass panel.
## [param raised] lifts it above the middle (editors whose bottom bar reaches under it).
static func rail(root: Control, list: BuildToolList, raised := RAIL_RAISED) -> PanelContainer:
	var p := BuildDockLayout.panel(root)
	p.name = "Schiene"
	p.set_anchors_and_offsets_preset(Control.PRESET_CENTER_LEFT, Control.PRESET_MODE_MINSIZE)
	p.grow_vertical = Control.GROW_DIRECTION_BOTH
	p.offset_left = BuildDockLayout.MARGIN
	p.offset_top = -raised
	p.offset_bottom = -raised
	var sb := p.get_theme_stylebox("panel") as StyleBoxFlat
	for side: int in 4:
		sb.set_content_margin(side as Side, 3.0)
	p.add_child(list)
	return p


## Bottom centre: a transparent strip that centres the context bar above the status line.
static func context(root: Control, bar: BuildContextBar) -> void:
	var strip := HBoxContainer.new()
	strip.name = "KontextStreifen"
	strip.alignment = BoxContainer.ALIGNMENT_CENTER
	strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	strip.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	strip.offset_left = BuildDockLayout.MARGIN
	strip.offset_right = -BuildDockLayout.MARGIN
	strip.offset_top = -BuildDockLayout.BOTTOM
	strip.offset_bottom = -BuildDockLayout.BOTTOM
	strip.grow_vertical = Control.GROW_DIRECTION_BEGIN
	root.add_child(strip)
	bar.add_theme_stylebox_override("panel", NeonMenuStyle.panel(4.0))
	NeonMenuStyle.glass_panel(bar)
	strip.add_child(bar)


## Right: properties, only open while something is selected.
static func properties(root: Control) -> BuildPropsPanel:
	var p := BuildPropsPanel.new()
	p.add_theme_stylebox_override("panel", NeonMenuStyle.panel(5.0))
	NeonMenuStyle.glass_panel(p)
	p.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	p.offset_right = -BuildDockLayout.MARGIN
	p.offset_left = -BuildDockLayout.MARGIN - BuildDockLayout.PROPS_W
	p.offset_top = BuildDockLayout.SIDE_TOP
	p.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	root.add_child(p)
	return p


## Status line: hint of the tool left; debug, pointer position and overview button right
## (no overview button without [param mini_cb]; "row" takes further labels).
static func status_bar(root: Control, mini_cb: Callable) -> Dictionary:
	var p := BuildDockLayout.panel(root, false)
	p.name = "Statuszeile"
	p.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	p.offset_left = BuildDockLayout.MARGIN
	p.offset_right = -BuildDockLayout.MARGIN
	p.offset_bottom = -BuildDockLayout.MARGIN
	p.offset_top = p.offset_bottom - BuildDockLayout.STATUS_H
	BuildDockLayout.slim(p, 1.5)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	p.add_child(row)
	var tool_lbl := BuildDockLayout.label(
		row, "", NeonMenuStyle.SIZE_SMALL, NeonMenuStyle.heading_color, true
	)
	tool_lbl.name = "Werkzeug"
	tool_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var hints := HintBar.new(NeonMenuStyle.SIZE_SMALL, 6)
	hints.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hints.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(hints)
	var hint := BuildDockLayout.label(row, "", NeonMenuStyle.SIZE_SMALL, NeonPalette.MOON)
	hint.name = "Status"
	hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hint.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hint.clip_text = true
	hint.visible = false
	var debug := BuildDockLayout.label(row, "", 6, NeonPalette.NEON_GREEN)
	debug.name = "Debug"
	debug.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	debug.visible = false
	var spot := BuildDockLayout.label(row, "", 6, NeonPalette.UI_TEXT_DIM)
	spot.name = "Position"
	spot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	if UiFonts.sans() != null:
		debug.add_theme_font_override("font", UiFonts.sans())
		spot.add_theme_font_override("font", UiFonts.sans())
	var out := {
		"tool": tool_lbl, "hints": hints, "hint": hint, "debug": debug, "spot": spot, "row": row
	}
	if mini_cb.is_valid():
		var mini := BuildDockLayout.square(&"map", "Übersichtskarte (U)", false, mini_cb, 12.0)
		mini.name = "Uebersicht"
		mini.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(mini)
		out["mini"] = mini
	return out


## Bottom right above the status line: frame of the overview map ([BuildPlans] fills it).
static func minimap(root: Control) -> PanelContainer:
	var p := BuildDockLayout.panel(root)
	p.name = "Uebersichtskarte"
	p.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	p.offset_right = -BuildDockLayout.MARGIN
	p.offset_bottom = -BuildDockLayout.BOTTOM
	p.offset_left = p.offset_right - BuildDockLayout.MINI_SIZE.x
	p.offset_top = p.offset_bottom - BuildDockLayout.MINI_SIZE.y
	p.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	p.grow_vertical = Control.GROW_DIRECTION_BEGIN
	p.visible = false
	return p


## Frame the gamepad draws around its control in a bar ([BuildDockPad]); on top, no mouse.
static func pad_ring(root: BuildDock) -> void:
	if root.has_node(^"PadRahmen"):
		return
	var ring := Panel.new()
	var tree := root.get_tree()
	var follow := func() -> void: sync_pad_ring(root, ring)
	tree.process_frame.connect(follow)
	ring.tree_exiting.connect(func() -> void: tree.process_frame.disconnect(follow))
	ring.name = "PadRahmen"
	ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ring.visible = false
	ring.z_index = 10
	# same rim as a focused Nivo Glass button ([method NeonMenuStyle.style_button])
	var sb := NeonMenuStyle.box(
		Color(0, 0, 0, 0), NeonMenuStyle.rim, NeonMenuStyle.RADIUS, 4.0, 6.0, 3.0, 2
	)
	ring.add_theme_stylebox_override("panel", sb)
	root.add_child(ring)


## Moves [param ring] around the control the pad stands on; hidden while a dialog on top
## holds the GUI focus (SpinBoxes give their focus up, so no focus owner is fine too).
static func sync_pad_ring(dock: BuildDock, ring: Panel) -> void:
	var item := dock.pad_item
	var f := dock.get_viewport().gui_get_focus_owner()
	var mine := f == null or (dock.pad_focus != null and dock.pad_focus.is_ancestor_of(f))
	ring.visible = (
		dock.pad_focus != null
		and item != null
		and is_instance_valid(item)
		and item.is_visible_in_tree()
		and mine
	)
	if ring.visible:
		var r := item.get_global_rect().grow(1.5 * dock.ui_scale)
		ring.position = (r.position - dock.global_position) / dock.ui_scale
		ring.size = r.size / dock.ui_scale
