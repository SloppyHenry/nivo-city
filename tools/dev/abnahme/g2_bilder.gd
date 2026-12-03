extends "res://tools/dev/ui/ui_e2e.gd"
## Bilder von Hauptmenü, Pausemenü und Editor für den Vorher-nachher-Vergleich (G2.9).
##   godot --path . --audio-driver Dummy --resolution 1280x800 --script tools/dev/abnahme/g2_bilder.gd \
##     -- <präfix>


func _menue() -> void:
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_ALWAYS_ON_TOP, true)
	await _frames(40)
	await _save("hauptmenue")
	await _click_node(_button("Neues Spiel"))
	await _frames(60)
	await _save("editor")
	await _through_editor()
	await _key(KEY_ENTER)
	if not await _wait_world(true):
		_check("Welt", false)
		return
	while root.has_node("WorldLoadScreen"):
		await process_frame
	await _frames(90)
	await _key(KEY_ESCAPE)
	await _frames(20)
	await _save("pause")
	_check("Bilder", true)


func _save(name: String) -> void:
	await _frames(10)
	var prefix: String = _args[0]
	root.get_texture().get_image().save_png("res://.gyro_tmp/shots/%s_%s.png" % [prefix, name])
