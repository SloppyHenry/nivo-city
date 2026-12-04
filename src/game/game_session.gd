class_name GameSession
extends Node
## Sitzung im Spielmodus: Pause, Speichern, Laden, Autosave, Hinweise. Spielzeit, Geld und
## Profil hält der Server; die Sitzung holt und übergibt sie über [member host].
## Läuft als Kind der Welt; [BuildMode] legt sie an und übergibt die Bausteine.
## ESC öffnet im Spielen das Pausemenü (statt zurück ins Hauptmenü), F5/F9 sind
## Schnellspeichern und Schnellladen.

const BOOT_TIMEOUT := 1800
const NOTICE_SECONDS := 6.0
const PREVIEW_SIZE := Vector2i(160, 90)
## Weiter als so viele Meter von der nächsten Straße: gespeicherte Stelle gilt als ungültig.
const MAX_STREET_DISTANCE := 30.0

## Server der Welt; liefert und übernimmt den Server-Teil der Spielstände. null beim Gast.
var host: GameHost
## Mehrspieler-Teil; null im Einzelspieler. Dann gibt es Pause und Spielstand-Plätze.
var net: NetSession
## Client der Welt; „Aussehen ändern“ schickt darüber die Anfrage.
var client: GameClient

var _build: BuildMode
var _drive: DriveController
var _modes: PlayerModeSwitch
var _bird: DebugCamera
var _sv: SubViewport
var _layer := CanvasLayer.new()
var _toast := Label.new()
var _toast_left := 0.0
var _menu: PauseMenu
var _active_dir: String = ""
var _life: CityLife
## Die Stadt mit Verkehr und Leuten; null vor [method start_when_ready].
var life: CityLife:
	get:
		return _life
var _boot_frames := 0


func setup(
	build: BuildMode,
	drive: DriveController,
	modes: PlayerModeSwitch,
	bird: DebugCamera,
	sv: SubViewport
) -> void:
	_build = build
	_drive = drive
	_modes = modes
	_bird = bird
	_sv = sv
	_active_dir = MapSource.active_dir
	process_mode = Node.PROCESS_MODE_ALWAYS
	_layer.layer = 30
	_layer.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_layer)
	_toast.theme = UiTheme.build()
	_toast.position = Vector2(8.0, 8.0)
	_toast.add_theme_color_override("font_color", NeonPalette.NEON_YELLOW)
	_toast.visible = false
	_layer.add_child(_toast)


func is_playing() -> bool:
	return _build != null and _build.mode == BuildSwitch.Mode.SPIELEN


func is_paused() -> bool:
	return _menu != null


## Spielmodus erst starten, wenn der Verkehr steht (er entsteht in den ersten Bildern);
## ohne Autos (Karte ohne Straßen) nach [constant BOOT_TIMEOUT] Bildern trotzdem.
func start_when_ready(life: CityLife) -> void:
	_life = life
	_boot_frames = 1


## true, bis der Spielmodus gestartet ist.
func is_booting() -> bool:
	return _boot_frames > 0


func _boot_step() -> void:
	_boot_frames += 1
	var cars: VehicleTraffic = _life.vehicles
	var ready := cars != null and not cars.vehicles.is_empty()
	if WorldLoadScreen.is_active():
		ready = ready and WorldLoadScreen.current.world_ready
	if not ready and _boot_frames < BOOT_TIMEOUT:
		return
	_boot_frames = 0
	_build.enter_play()
	if not GameContext.pending_save.is_empty():
		apply(GameContext.pending_save)
		GameContext.pending_save = {}
	show_notice(GameContext.notice)
	GameContext.notice = ""


func _process(delta: float) -> void:
	if _boot_frames > 0:
		_boot_step()
		return
	var loading := WorldLoadScreen.is_active()
	if host != null:
		var paused := net == null and get_tree().paused
		host.set_clock_running(is_playing() and not loading and not paused)
	if _toast_left > 0.0:
		_toast_left -= delta
		_toast.visible = _toast_left > 0.0


## Die Ampeln folgen [param clock] (auch nach einem Neubau des Straßennetzes).
func share_light_clock(clock: Callable) -> void:
	if _life != null and _life.controller != null:
		_life.controller.clock = clock


func show_notice(text: String) -> void:
	if text.is_empty():
		return
	_toast.text = text
	_toast.visible = true
	_toast_left = NOTICE_SECONDS


## Aktueller Zustand im Dateiformat von [SaveGame].
func capture() -> Dictionary:
	var spot := _modes.spot()
	var data := {
		"karte": SaveGame.map_ref(_active_dir, _build.map.map_name),
		"spieler":
		{
			"modus": int(_modes.mode),
			"x": spot.x,
			"z": spot.y,
			"yaw": _modes.heading(),
		},
		"datum": Time.get_datetime_string_from_system(),
	}
	var interiors := get_parent().get_node_or_null("InteriorGame") as InteriorGame
	if interiors != null and not interiors.place.is_empty():
		data["spieler"]["ort"] = interiors.place.duplicate()
	data.merge(host.snapshot())
	return data


## Verkleinerter Bildschirminhalt der Spielwelt; leer, wenn es kein Bild gibt (ohne Fenster).
func _preview() -> Image:
	var tex := _sv.get_texture() if _sv != null else null
	var img := tex.get_image() if tex != null else null
	if img == null or img.is_empty():
		return null
	img.resize(PREVIEW_SIZE.x, PREVIEW_SIZE.y, Image.INTERPOLATE_BILINEAR)
	return img


func save(slot: String) -> bool:
	if not is_playing():
		return false
	if net != null:
		return net.save()
	var ok := SaveGame.write(slot, capture(), _preview())
	show_notice("%s gespeichert" % SaveGame.slot_label(slot) if ok else "Speichern fehlgeschlagen")
	return ok


func quick_save() -> bool:
	return save(SaveGame.QUICK)


func autosave() -> void:
	if net != null:
		net.save(false)
	elif is_playing():
		SaveGame.write(SaveGame.AUTO, capture(), _preview())


## Stand laden: gleiche Karte direkt, sonst Welt neu starten.
func load_slot(slot: String) -> bool:
	if net != null:
		show_notice("Laden geht im Mehrspieler nicht")
		return false
	var data := SaveGame.read(slot)
	if data.is_empty():
		show_notice("Spielstand nicht lesbar")
		return false
	get_tree().paused = false
	SaveLauncher.start(data)
	return true


func quick_load() -> bool:
	return load_slot(SaveGame.QUICK)


## Gespeicherten Zustand nach dem Laden der Welt anwenden (Server-Teil, Position, Modus).
## [param data] muss durch [method SaveGame.sanitize] gegangen sein.
func apply(data: Dictionary) -> void:
	host.restore(data)
	place(data["spieler"])


## Spielfigur an die Stelle [param s] {x, z, yaw, modus} stellen.
func place(s: Dictionary) -> void:
	var pos := Vector2(float(s["x"]), float(s["z"]))
	var yaw := float(s["yaw"])
	# Im Mehrspieler gilt die Stelle des Servers, auch abseits der Straßen.
	var inside: Dictionary = s.get("ort", {})
	if net == null and inside.is_empty() and _off_street(pos):
		var start := MapGeometry.nearest_street(
			_build.map, BuildPlayer.start_point(_build.map, pos)
		)
		if not start.is_empty():
			pos = start["pos"]
			var dir: Vector2 = start["dir"]
			yaw = atan2(dir.x, dir.y)
		show_notice("Gespeicherte Stelle gibt es nicht mehr – Start am Startpunkt")
	_modes.put(pos, yaw, int(s["modus"]) as PlayerModeSwitch.Mode)
	var interiors := get_parent().get_node_or_null("InteriorGame") as InteriorGame
	if interiors != null and not inside.is_empty():
		interiors.enter_saved(inside)


func _off_street(pos: Vector2) -> bool:
	var near := MapGeometry.nearest_street(_build.map, pos)
	return near.is_empty() or (near["pos"] as Vector2).distance_to(pos) > MAX_STREET_DISTANCE


func open_pause() -> void:
	if _menu != null or not is_playing():
		return
	_menu = PauseMenu.new()
	_menu.session = self
	_menu.process_mode = Node.PROCESS_MODE_ALWAYS
	_menu.closed.connect(close_pause)
	_layer.add_child(_menu)
	get_tree().paused = net == null


func close_pause() -> void:
	if _menu == null:
		return
	_menu.queue_free()
	_menu = null
	get_tree().paused = false


## Zurück ins Hauptmenü (mit Autosave).
func to_main_menu() -> void:
	autosave()
	close_pause()
	GameContext.reset()
	EventBus.returned_to_menu.emit()
	SceneRouter.go_to(SceneRouter.MAIN_MENU)


## Beenden mit Autosave.
func quit_game() -> void:
	autosave()
	get_tree().paused = false
	await SceneRouter.fade_out()
	SceneRouter.quit_clean()


func return_to_build() -> void:
	close_pause()
	_build.enter_build()


func _unhandled_input(event: InputEvent) -> void:
	if not is_playing() or SceneRouter.is_busy():
		return
	var back := event.is_action_pressed("ui_cancel") or event.is_action_pressed("pause_menu")
	if _menu == null and back:
		get_viewport().set_input_as_handled()
		open_pause()
		return
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo or _menu != null:
		return
	if key.physical_keycode == KEY_F5:
		get_viewport().set_input_as_handled()
		quick_save()
	elif key.physical_keycode == KEY_F9:
		get_viewport().set_input_as_handled()
		quick_load()


func _notification(what: int) -> void:
	if what == Node.NOTIFICATION_WM_CLOSE_REQUEST:
		autosave()
