class_name MainMenuChrome
extends RefCounted
## Decoration of the main menu beside the buttons: tagline under the logo,
## player card at the bottom left and the newest save game for "Continue".


## "BAU DEINE STADT" in spaced capitals under the logo.
static func add_tagline(root: Control, below: Control) -> Label:
	var l := Label.new()
	l.name = "Tagline"
	l.text = "BAU DEINE STADT"
	var spaced := FontVariation.new()
	spaced.base_font = UiFonts.sans_medium()
	spaced.spacing_glyph = 2
	l.add_theme_font_override("font", spaced)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", NeonMenuStyle.SIZE_SMALL)
	l.add_theme_color_override("font_color", NeonPalette.SCHEME_VIOLET_COOL)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.position = Vector2(below.offset_left, below.offset_bottom + 2.0)
	l.size = Vector2(below.offset_right - below.offset_left, 10.0)
	root.add_child(l)
	return l


## Glass card with avatar ring, name and account state; at the bottom left. Shows the
## Nivo account of this device ([CentralLogin]); without one it invites to log in (click).
static func add_player_card(root: Control) -> PanelContainer:
	var card := PanelContainer.new()
	card.name = "PlayerCard"
	card.add_theme_stylebox_override("panel", NeonMenuStyle.card(5.0))
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	card.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	card.anchor_top = 1.0
	card.anchor_bottom = 1.0
	card.offset_left = 29.0
	card.offset_right = 133.0
	card.offset_top = -60.0
	card.offset_bottom = -30.0
	root.add_child(card)
	NeonMenuStyle.glass_panel(card, NeonMenuBg.Kind.CARD, NeonMenuStyle.RADIUS)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	card.add_child(row)
	var ring := UiIcon.new(&"user", NeonPalette.MOON, 18.0)
	ring.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(ring)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 0)
	col.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(col)
	var central := CentralLogin.read()
	var account: Dictionary = central if not central.is_empty() else LocalAccounts.current
	var nick := String(account.get("nick", ""))
	_line(col, nick if not nick.is_empty() else "Spieler", NeonPalette.UI_TEXT, 7)
	var state := "Nivo-Konto" if not central.is_empty() else "Nicht angemeldet · Anmelden"
	_line(col, state, NeonPalette.UI_TEXT_DIM, 6)
	card.tooltip_text = "" if not central.is_empty() else "Anmelden oder Konto anlegen"
	return card


static func _line(parent: Control, text: String, col: Color, size: int) -> void:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	l.clip_text = true
	parent.add_child(l)


## Slot of the most recently written save game; "" if there is none.
static func newest_slot() -> String:
	var best := ""
	var best_time := -1
	for slot: String in SaveGame.slots():
		var path := SaveGame.slot_dir(slot).path_join(SaveGame.FILE)
		if not FileAccess.file_exists(path):
			continue
		var t := int(FileAccess.get_modified_time(path))
		if t > best_time:
			best_time = t
			best = slot
	return best


## Amber key-cap navigation hints at the bottom of the main menu.
static func add_hints(root: Control) -> HintBar:
	var bar := HintBar.new(7, 10)
	bar.anchor_top = 1.0
	bar.anchor_bottom = 1.0
	bar.offset_left = 150.0
	bar.offset_top = -18.0
	bar.offset_right = 500.0
	bar.offset_bottom = -4.0
	bar.set_hints(
		[["↑/↓", "Auswahl"], ["Enter", "Bestätigen"]],
		[["Steuerkreuz", "Auswahl"], ["A", "Bestätigen"]]
	)
	root.add_child(bar)
	return bar
