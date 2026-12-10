class_name GameSession
extends Node
## Session in play mode: pause, save, load, autosave, hints. The server holds game time, money and
## profile; the session fetches and hands them over through [member host].
## Runs as a child of the world; [BuildMode] creates it and passes in the building blocks.
## While playing, ESC opens the pause menu (instead of going back to the main menu); F5/F9 are
## quick save and quick load.

const BOOT_TIMEOUT := 1800
const NOTICE_SECONDS := 6.0
const PREVIEW_SIZE := Vector2i(160, 90)
## Farther than this many meters from the nearest street: the saved spot counts as invalid.
const MAX_STREET_DISTANCE := 30.0

## The world's server; provides and takes over the server part of save games. null for a guest.
var host: GameHost
## Multiplayer part; null in single player. Then there are pause and save slots.
var net: NetSession
## The world's client; "Change appearance" sends its request through it.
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
## The city with traffic and people; null before [method start_when_ready].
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


## Starts play mode only once traffic is up (it appears in the first frames);
## without cars (map without streets) anyway after [constant BOOT_TIMEOUT] frames.
func start_when_ready(life: CityLife) -> void:
	_life = life
	_boot_frames = 1


## true until play mode has started.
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
	elif net == null:
		_start_at_home()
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


## The traffic lights follow [param clock] (also after a street network rebuild).
func share_light_clock(clock: Callable) -> void:
	if _life != null and _life.controller != null:
		_life.controller.clock = clock


func show_notice(text: String) -> void:
	if text.is_empty():
		return
	_toast.text = text
	_toast.visible = true
	_toast_left = NOTICE_SECONDS


## Current state in the [SaveGame] file format.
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


## Scaled-down screen contents of the game world; empty if there is no image (no window).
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


## Loads a save: same map directly, otherwise restarts the world.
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


## Applies the saved state after the world has loaded (server part, position, mode).
## [param data] must have gone through [method SaveGame.sanitize].
func apply(data: Dictionary) -> void:
	host.restore(data)
	place(data["spieler"])


## Puts the player figure at spot [param s] {x, z, yaw, modus}.
func place(s: Dictionary) -> void:
	var pos := Vector2(float(s["x"]), float(s["z"]))
	var yaw := float(s["yaw"])
	# In multiplayer the server's spot applies, even away from the streets.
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


## New single-player game: start inside an apartment instead of in a car on the street.
func _start_at_home() -> void:
	var buildings := (
		get_parent().get_node_or_null("PixelViewport/SubViewport/Scene3D/Buildings")
		as CityBuildings
	)
	if buildings == null:
		return
	var near := BuildPlayer.start_point(_build.map, Vector2(_build.map.bounds.get_center()))
	var spot := ServerHomes.solo_start(
		buildings.placements, _build.map, near, GameMessage.LOCAL_PLAYER
	)
	if not spot.is_empty():
		place(spot)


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


## Back to the main menu (with autosave).
func to_main_menu() -> void:
	autosave()
	close_pause()
	GameContext.reset()
	EventBus.returned_to_menu.emit()
	SceneRouter.go_to(SceneRouter.MAIN_MENU)


## Quit with autosave.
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
