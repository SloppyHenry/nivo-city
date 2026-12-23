extends SceneTree
## Page "Mitwirkende & Lizenzen": opens it from the main menu and from the settings with key and
## pad events only, takes pictures and measures how the radio list scrolls.
##   godot --path . --resolution 1280x720 --script tools/dev/start.gd -- \
##     res://tools/dev/bilder/lizenzen_shot.gd
## Pictures: .tmp/shots/lizenzen/*.png. End: "LIZENZEN SHOT fertig".

const DIR := "res://.tmp/shots/lizenzen/"
const SCROLL_FRAMES := 240

var _menu: Control
var _failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(DIR)
	AudioServer.set_bus_mute(0, true)
	LocalAccounts.current = {"konto": "konto_dev", "nick": "Dev"}
	change_scene_to_file("res://src/ui/main_menu/main_menu.tscn")
	await _wait(4.0)
	_menu = current_scene as Control
	(_menu.get_node("%SettingsButton") as Control).grab_focus()
	await _press(&"ui_down")
	await _shot("0_hauptmenue")
	await _press(&"ui_accept")
	await _wait(0.4)
	for name: String in ["projekt", "musik", "klaenge", "modelle", "schriften", "software"]:
		await _shot("1_" + name)
		await _press(&"ui_tab_next")
	await _press(&"ui_tab_next")
	await _measure()
	await _details()
	await _from_settings()
	print("LIZENZEN SHOT fertig, Fehler: %d" % _failed)
	quit(_failed)


## Radio list from top to bottom, frame by frame.
func _measure() -> void:
	var page := _page(_menu)
	var scroll: ScrollContainer = page.get("_scroll")
	var bar := scroll.get_v_scroll_bar()
	var longest := 0.0
	var start := Time.get_ticks_usec()
	var last := start
	for i: int in SCROLL_FRAMES:
		scroll.scroll_vertical = int(bar.max_value * i / SCROLL_FRAMES)
		await process_frame
		var now := Time.get_ticks_usec()
		longest = maxf(longest, (now - last) / 1000.0)
		last = now
	var mean := (last - start) / 1000.0 / SCROLL_FRAMES
	print("Musik scrollen: %.1f ms im Mittel, %.1f ms längstes Bild" % [mean, longest])
	await _shot("2_musik_ende")


## Right to the buttons, back to the list, then a license text.
func _details() -> void:
	var page := _page(_menu)
	page.call(&"show_section", 4)
	await _press(&"ui_down")
	await _press(&"ui_accept")
	_check("A führt zu den Knöpfen", (page.get("_detail") as Node).is_ancestor_of(_focus()))
	await _shot("3_knoepfe")
	await _press(&"ui_cancel")
	_check("B führt zur Liste", _focus() is LicenseRow)
	var buttons: Array = (page.get("_detail") as LicenseDetail).buttons()
	(buttons.back() as Button).grab_focus()
	await _press(&"ui_accept")
	await _wait(0.3)
	await _shot("4_lizenztext")
	await _press(&"ui_cancel")
	_check("B schließt den Text", _focus() is LicenseRow)
	await _press(&"ui_cancel")
	await _wait(0.3)
	_check("B schließt die Seite", _page(_menu) == null)
	_check("Fokus zurück im Menü", _focus() == _menu.get_node("%LicensesButton"))


func _from_settings() -> void:
	await _press(&"ui_up")
	await _press(&"ui_accept")
	await _wait(0.4)
	await _shot("5_grafik")
	await _press(&"ui_tab_previous")
	await _shot("5_einstellungen")
	await _press(&"ui_accept")
	await _wait(0.4)
	await _shot("6_aus_einstellungen")
	var settings := _menu.get_node("SettingsMenu")
	_check("Seite aus den Einstellungen", _page(settings) != null)
	await _press(&"ui_cancel")
	await _wait(0.3)
	_check("Zurück in den Einstellungen", _page(settings) == null and settings.is_inside_tree())
	_check("Fokus zurück im Reiter", settings.is_ancestor_of(_focus()))


func _page(parent: Node) -> LicensesScreen:
	return parent.get_node_or_null("LicensesScreen") as LicensesScreen


func _focus() -> Control:
	return root.gui_get_focus_owner()


func _check(what: String, ok: bool) -> void:
	print("%s: %s" % ["ok" if ok else "FEHLER", what])
	if not ok:
		_failed += 1


func _press(action: StringName) -> void:
	for down: bool in [true, false]:
		var event := InputEventAction.new()
		event.action = action
		event.pressed = down
		Input.parse_input_event(event)
		await process_frame
		await process_frame


func _wait(seconds: float) -> void:
	await create_timer(seconds).timeout


func _shot(file: String) -> void:
	await _wait(0.2)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(DIR + file + ".png")
