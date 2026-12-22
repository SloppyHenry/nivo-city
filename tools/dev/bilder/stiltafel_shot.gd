extends Control
## Style board: the building blocks of the UI side by side, for looking at them.
##   godot --path . res://tools/dev/bilder/stiltafel_shot.tscn -- out=<dir>

const KEYS := "WASD: laufen · E: einsteigen · J: Aufträge · Esc: Zu · ↑/↓: Wählen · Entf: Weg"

var _out := "user://stiltafel"


func _ready() -> void:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("out="):
			_out = a.trim_prefix("out=")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(_out))
	theme = UiTheme.build()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var ground := ColorRect.new()
	ground.color = NeonPalette.ASPHALT
	ground.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(ground)
	var cols := HBoxContainer.new()
	cols.position = Vector2(12, 100)
	cols.add_theme_constant_override("separation", 14)
	add_child(cols)
	_keys(cols)
	_controls(cols)
	_bars(cols)
	_notices()
	for i: int in 12:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var path := _out.path_join("stiltafel.png")
	print("STILTAFEL ", get_viewport().get_texture().get_image().save_png(path))
	get_tree().quit()


func _column(parent: Control, width: float) -> VBoxContainer:
	var col := VBoxContainer.new()
	col.custom_minimum_size.x = width
	col.add_theme_constant_override("separation", 6)
	parent.add_child(col)
	return col


func _keys(parent: Control) -> void:
	var col := _column(parent, 150.0)
	for size_px: int in [6, 7, 8, 14, 22]:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 3)
		for key: String in (
			["W", "I", "J", "WASD"] if size_px > 9 else ["W", "I", "J", "Q", "Esc", "WASD"]
		):
			row.add_child(KeyCap.cap(key, size_px))
		col.add_child(row)


func _controls(parent: Control) -> void:
	var col := _column(parent, 170.0)
	var edit := LineEdit.new()
	edit.placeholder_text = "Suchen …"
	col.add_child(edit)
	var pick := OptionButton.new()
	pick.add_item("Auswahl")
	col.add_child(pick)
	var check := CheckButton.new()
	check.text = "Schalter"
	check.button_pressed = true
	col.add_child(check)
	var slider := HSlider.new()
	slider.value = 40.0
	col.add_child(slider)
	for primary: bool in [false, true]:
		col.add_child(NeonMenuStyle.icon_button(&"check", "Knopf", primary))
	var tabs := TabContainer.new()
	for title: String in ["Anzeige", "Grafik", "Ton"]:
		var page := Control.new()
		page.name = title
		tabs.add_child(page)
	col.add_child(tabs)


func _bars(parent: Control) -> void:
	var col := _column(parent, 250.0)
	for id: StringName in [&"house", &"terrain"]:
		col.add_child(
			NeonGlassStyle.nav_btn(id, "Leiste", id == &"house", func() -> void: pass, true)
		)
	for chosen: bool in [false, true]:
		var tile := PanelContainer.new()
		tile.add_theme_stylebox_override(
			"panel", HoloFrame.tile_card(NeonPalette.NEON_PINK, chosen)
		)
		NeonGlassStyle.lbl(tile, "Kachel", 7, NeonPalette.UI_TEXT)
		col.add_child(tile)
	var hints := HintBar.new(7, 8)
	hints.set_hints([["Tab", "Tab"], ["V", "Verkaufen"], ["Esc", "Zu"]], [["B", "Zu"]])
	col.add_child(hints)


func _notices() -> void:
	var saved := HudToast.new("A")
	var ring := HudToast.new("B")
	var warn := HudToast.new("C")
	for toast: HudToast in [saved, ring, warn]:
		add_child(toast)
	saved.say("Spielstand 1 gespeichert", 60.0)
	ring.say_keys("Mia klingelt · T: Türöffner", 60.0)
	warn.say("Speichern fehlgeschlagen", 60.0, NeonPalette.NEON_ORANGE)
	saved.offset_top = 8.0
	var prompt := ActionPrompt.use_key("Probe", func() -> String: return "Einsteigen")
	add_child(prompt)
	var line := HudParts.glass(HudLook.of(SettingsOptions.HudStyle.GEDAEMPFT), 6, Vector2(6, 3))
	line.position = Vector2(12, 8)
	line.add_child(KeyCap.row(KEYS, 7))
	add_child(line)
