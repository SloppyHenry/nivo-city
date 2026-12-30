extends Node
## Autoload "SceneRouter": switches scenes with a black fade and puts the
## FPS layer on top of everything once.
##
## Runs independently of the time scale (PROCESS_MODE_ALWAYS).

const MAIN_MENU: String = "res://src/ui/main_menu/main_menu.tscn"
const WORLD: String = "res://src/world/world.tscn"
const BUILD_WORLD: String = "res://src/build/build_world.tscn"
const FPS_OVERLAY: String = "res://src/ui/components/fps_overlay.tscn"
const FADE_TIME: float = 0.25
## Delay between stopping the sounds and quitting (the audio engine releases voices late).
const QUIT_DELAY: float = 0.15

var _is_busy: bool = false
var _is_quitting: bool = false
var _layer: CanvasLayer
var _fade: ColorRect
var _music: LoopPlayer


## Builds the overlay and adds the FPS layer as soon as it exists.
func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	# The exported server has neither picture nor sound (nor their files).
	if OS.has_feature("dedicated_server"):
		return
	_apply_app_icon()
	_build_overlay()
	_add_fps_overlay()
	_add_music()
	_add_reference_overlay()


## Development only: reference pictures over the game (tools/dev/ui/reference_overlay.gd).
func _add_reference_overlay() -> void:
	const PATH := "res://tools/dev/ui/reference_overlay.gd"
	if OS.is_debug_build() and ResourceLoader.exists(PATH):
		add_child((load(PATH) as GDScript).new() as Node)


## Sets the game logo as the app icon at runtime. Needed so the macOS dock shows the logo instead
## of the Godot icon even when starting through the Godot binary (editor/terminal).
func _apply_app_icon() -> void:
	var path: String = ProjectSettings.get_setting("application/config/icon", "")
	var texture: Texture2D = load(path) as Texture2D if ResourceLoader.exists(path) else null
	if texture == null:
		push_warning("App-Icon nicht gefunden: %s" % path)
		return
	DisplayServer.set_icon(texture.get_image())


## Background music: keeps playing across scenes (playback only, no logic).
func _add_music() -> void:
	var music := LoopPlayer.new()
	music.name = "Music"
	add_child(music)
	music.start_loop(SoundPaths.MUSIC, &"Music", SoundPaths.MUSIC_DB)
	_music = music


## The built-in music on or off: off while the radio ([RadioPlayer]) takes over.
func set_menu_music(on: bool) -> void:
	if _music == null or _music.playing == on:
		return
	if on:
		_music.play()
	else:
		_music.stop()


## Quits the game cleanly: stop all sound players first, wait briefly
## (the audio engine only frees its voices on the next update), then quit.
func quit_clean() -> void:
	if _is_quitting:
		return
	_is_quitting = true
	AudioShutdown.stop_all(get_tree().root)
	var timer: SceneTreeTimer = get_tree().create_timer(QUIT_DELAY)
	timer.timeout.connect(get_tree().quit)


## Window close request (or Cmd+Q): quit cleanly instead of aborting hard.
func _notification(what: int) -> void:
	if what == Node.NOTIFICATION_WM_CLOSE_REQUEST:
		quit_clean()


## Own CanvasLayer at the very top with a black color rect.
func _build_overlay() -> void:
	_layer = CanvasLayer.new()
	_layer.layer = 100
	add_child(_layer)
	_fade = ColorRect.new()
	_fade.color = Color.BLACK
	_fade.modulate.a = 0.0
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_layer.add_child(_fade)


## Adds the FPS overlay only once the scene exists.
func _add_fps_overlay() -> void:
	if not ResourceLoader.exists(FPS_OVERLAY):
		return
	var scene: PackedScene = load(FPS_OVERLAY) as PackedScene
	if scene != null:
		_layer.add_child(scene.instantiate())


## True while a transition is running (clicks are blocked meanwhile).
func is_busy() -> bool:
	return _is_busy


## Fades in, switches the scene and fades out again.
func go_to(scene_path: String) -> void:
	if _is_busy:
		return
	_is_busy = true
	_fade.mouse_filter = Control.MOUSE_FILTER_STOP
	await _tween_fade(1.0)
	var screen: WorldLoadScreen = null
	if scene_path == BUILD_WORLD:
		screen = WorldLoadScreen.open(get_tree().root)
		await _tween_fade(0.0)
	var err: Error = get_tree().change_scene_to_file(scene_path)
	if err != OK:
		push_error("Szenenwechsel nach %s fehlgeschlagen: %s" % [scene_path, error_string(err)])
	await get_tree().process_frame
	if screen != null:
		# Last in the tree: receives input before the world.
		get_tree().root.move_child(screen, -1)
		WorldLoader.run(screen)
	else:
		await get_tree().process_frame  # the old scene frees its last parts
		_give_memory_back()
	await _tween_fade(0.0)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_is_busy = false


## Behind the black screen: the free memory a city leaves goes back to the system
## (Linux; other systems do it themselves or offer no way).
func _give_memory_back() -> void:
	const NATIVE := &"FreeMemoryNative"
	if ClassDB.class_exists(NATIVE):
		ClassDB.class_call_static(NATIVE, &"give_back")


## Fade in only (e.g. before quitting).
func fade_out() -> void:
	await _tween_fade(1.0)


## Tweens the alpha of the color rect smoothly.
func _tween_fade(target_alpha: float) -> void:
	var tween: Tween = create_tween()
	tween.tween_property(_fade, "modulate:a", target_alpha, FADE_TIME)
	await tween.finished
