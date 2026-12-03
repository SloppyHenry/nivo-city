extends "res://tools/dev/ui/ui_e2e.gd"
## Abnahme G1b im Fenster mit headless Gegenstellen: erst hosten (Gast kommt dazu und geht),
## dann einem dedizierten Server beitreten (anderer Gast sichtbar, Server fällt aus).
## Bilder `.gyro_tmp/shots/g1b_*.png`.
##   godot --path . --audio-driver Dummy --resolution 1280x720 --script tools/dev/abnahme/g1b_fenster.gd

const HOST_PORT := 24597
const SERVER_PORT := 24596
const WORLD := "g1b_fenster"
const SETTINGS := "user://settings.cfg"
const ACCOUNTS := "g1b_fenster_konten"

var _processes: Array[int] = []


func _menue() -> void:
	var before := FileAccess.get_file_as_bytes(SETTINGS)
	var store: GDScript = load("res://src/game/server/world_store.gd")
	store.set("root", "user://server_e2e")
	DirAccess.remove_absolute(AvatarStore.path)
	DirAccess.remove_absolute("user://server/%s.json" % ACCOUNTS)
	await _hosting()
	await _joining()
	for pid: int in _processes:
		OS.kill(pid)
	_remove("user://server_e2e/neontal")
	_remove("user://server/" + WORLD)
	DirAccess.remove_absolute("user://server/%s.json" % ACCOUNTS)
	DirAccess.remove_absolute(AvatarStore.path)
	if not before.is_empty():
		FileAccess.open(SETTINGS, FileAccess.WRITE).store_buffer(before)


func _hosting() -> void:
	await _open_screen("Wirtin", HOST_PORT)
	await _shot_always("menue")
	await _arrow_keys()
	await _look_choice()
	await _click_node(_button("Hosten …"))
	await _frames(10)
	await _key(KEY_ENTER)
	if not await _enter_world("Host: Welt im Spielmodus"):
		return
	var host := current_scene.get_node("GameHost")
	_check("Host: Port offen", await _until(func() -> bool: return host.call("port") == HOST_PORT))
	await _on_foot()
	var guest := _spawn_walker("Besucher", HOST_PORT)
	var others := _others()
	_check("Host: Gast sichtbar", await _until(func() -> bool: return others.call("count") == 1))
	await _frames(120)
	_check_figure(others, "Besucher")
	await _shot_always("host_mit_gast")
	await _key(KEY_ESCAPE)
	await _key(KEY_ESCAPE)
	await _frames(20)
	_check("Host: Pause hält nichts an", not paused)
	OS.kill(guest)
	_check("Host: Gast weg", await _until(func() -> bool: return others.call("count") == 0))
	await _main_menu()


## „Aussehen …“ im Menü: Zufall, übernehmen, gespeichert.
func _look_choice() -> void:
	await _click_node(_button("Aussehen …"))
	await _frames(30)
	await _click_node(_button("ZUFALL"))
	await _frames(30)
	await _click_node(_button("ÜBERNEHMEN"))
	await _frames(10)
	_check("Menü: Figur gespeichert", not AvatarStore.avatar().is_empty())


## Die Figur des Mitspielers ist die, die er selbst gewählt hat (aus dem Namen).
func _check_figure(others: Node, player: String) -> void:
	# IDs sind Konto-IDs (G1d); in der Runde ist genau ein anderer.
	var figures: Dictionary = others.get("_figures")
	var figure: Node = figures.values()[0] if figures.size() == 1 else null
	var wanted := AvatarProfile.generate(player.hash()).to_dict()
	var worn: Dictionary = {}
	if figure != null:
		worn = figure.get("body").get("config").call("to_dict")
	_check("Figur von %s" % player, JSON.stringify(worn) == JSON.stringify(wanted))
	var own: Node = current_scene.get_node("PlayerModeSwitch").get("avatar").get("body")
	_check("zwei verschiedene Figuren", own.get("config").call("to_dict") != worn)


## Mit ↓ erreicht man jedes Feld bis „Beitreten“.
func _arrow_keys() -> void:
	var seen: Array[String] = []
	for i: int in 14:
		var focus := root.gui_get_focus_owner()
		if focus != null:
			seen.append(str(focus.get("text")))
		if focus == _button("Beitreten"):
			break
		await _key(KEY_DOWN)
	var reached := root.gui_get_focus_owner() == _button("Beitreten")
	_check("Menü mit Pfeiltasten bedienbar", reached and seen.size() >= 5, str(seen))


func _joining() -> void:
	var server := _spawn(
		["--", "--server", "--port", str(SERVER_PORT), "--welt", WORLD, "--konten", ACCOUNTS]
	)
	await _frames(200)
	await _open_screen("Fensterkind", SERVER_PORT)
	await _click_node(_button("Beitreten"))
	await _frames(10)
	var mask := current_scene.get_node("MultiplayerScreen").get_node_or_null("LoginScreen")
	_check("Gast: Anmeldemaske beim Beitreten", mask != null)
	if mask != null:
		await _shot_always("anmeldemaske")
		await _register_in(mask, "Fensterkind", "kind@e2e.test")
	if not await _enter_world("Gast: Welt im Spielmodus"):
		return
	var client := current_scene.get_node("GameClient")
	var welcomed := func() -> bool: return client.get("state").get("welcomed")
	_check("Gast: willkommen", await _until(welcomed))
	_check("Gast: kein Server im Prozess", not current_scene.has_node("GameHost"))
	await _on_foot()
	await _key(KEY_ESCAPE)
	await _frames(10)
	var mode := int(current_scene.get_node("PlayerModeSwitch").get("mode"))
	var pause := _button("Hauptmenü") != null
	_check("Gast: Esc öffnet die Pause statt des Vogels", mode == 1 and pause, str(mode))
	await _key(KEY_ESCAPE)
	await _frames(10)
	_spawn_walker("Nachbar", SERVER_PORT)
	var others := _others()
	_check(
		"Gast: Mitspieler sichtbar", await _until(func() -> bool: return others.call("count") == 1)
	)
	await _frames(120)
	_check_figure(others, "Nachbar")
	var wanted := AvatarStore.avatar()
	_check("Gast: eigene Figur aus dem Menü", client.get("state").get("avatar") == wanted)
	var line: Label = current_scene.get_node("Hud/StatusLine")
	_check("Gast: HUD vom Server", line.text.ends_with("200 CR"), line.text)
	await _shot_always("gast_mit_nachbar")
	OS.kill(server)
	var notice := func() -> bool: return current_scene != null and current_scene.has_node("Notice")
	_check("Gast: Abbruch führt ins Menü mit Hinweis", await _until(notice, 1800))
	await _frames(60)
	await _shot_always("abbruch")


func _open_screen(player: String, port: int) -> void:
	await _click_node(_button("Mehrspieler"))
	await _frames(10)
	var screen := current_scene.get_node("MultiplayerScreen")
	(screen.get("name_edit") as LineEdit).text = player
	(screen.get("port_edit") as LineEdit).text = str(port)
	(screen.get("address_edit") as LineEdit).text = "127.0.0.1"


func _enter_world(label: String) -> bool:
	var ok := await _wait_world(true)
	var from := Time.get_ticks_msec()
	while root.has_node("WorldLoadScreen") or _loading():
		if Time.get_ticks_msec() - from > 30000:
			break
		await process_frame
	await _frames(30)
	_check(label, ok)
	return ok


func _loading() -> bool:
	var screen: GDScript = load("res://src/ui/loading_screen/world_load_screen.gd")
	return screen.call("is_active")


## Aussteigen bzw. aus dem Vogel zu Fuß.
func _on_foot() -> void:
	var modes := current_scene.get_node("PlayerModeSwitch")
	if int(modes.get("mode")) == 2:
		await _key(KEY_E)
	elif int(modes.get("mode")) == 0:
		await _key(KEY_G)
	await _frames(60)
	_check("zu Fuß", int(modes.get("mode")) == 1, str(modes.get("mode")))


func _others() -> Node:
	return current_scene.get_node("PixelViewport/SubViewport/Scene3D/RemotePlayers")


## Headless-Gast, der neben der Startstelle des Servers hin und her geht.
func _spawn_walker(player: String, port: int) -> int:
	var args := [
		"--script", "tools/dev/abnahme/g1b_start.gd", "--", "--role", "laeufer", "--dauer", "60"
	]
	args.append_array(["--name", player, "--port", str(port), "--x", "-3", "--z", "4"])
	return _spawn(args)


func _spawn(args: Array) -> int:
	var full := ["--headless", "--path", ProjectSettings.globalize_path("res://")]
	full.append_array(args)
	var pid := OS.create_process(OS.get_executable_path(), PackedStringArray(full))
	_processes.append(pid)
	return pid


func _main_menu() -> void:
	await _key(KEY_ESCAPE)
	await _key(KEY_ESCAPE)
	await _frames(10)
	var button := _button("Hauptmenü")
	if button == null:
		await _key(KEY_ESCAPE)
		await _frames(10)
		button = _button("Hauptmenü")
	_check("Pausemenü ohne Laden", button != null and _button("Laden …") == null)
	if button != null:
		await _click_node(button)
	var back := func() -> bool: return _button("Neues Spiel") != null
	_check("zurück im Hauptmenü", await _until(back))
	await _frames(40)


func _until(done: Callable, frames: int = 1200) -> bool:
	for i: int in frames:
		if done.call():
			return true
		await process_frame
	return false


func _remove(dir: String) -> void:
	for file: String in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir.path_join(file))
	DirAccess.remove_absolute(dir)


func _shot_always(name: String) -> void:
	await _frames(6)
	DirAccess.make_dir_recursive_absolute("res://.gyro_tmp/shots")
	root.get_texture().get_image().save_png("res://.gyro_tmp/shots/g1b_%s.png" % name)
