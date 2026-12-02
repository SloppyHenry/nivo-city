extends Node
## Autoload "SceneRouter": wechselt Szenen mit einer schwarzen Blende und legt
## die FPS-Schicht einmalig über alles.
##
## Läuft unabhängig vom Zeitmaß (PROCESS_MODE_ALWAYS).

const MAIN_MENU: String = "res://src/ui/main_menu/main_menu.tscn"
const WORLD: String = "res://src/world/world.tscn"
const BUILD_WORLD: String = "res://src/build/build_world.tscn"
const FPS_OVERLAY: String = "res://src/ui/components/fps_overlay.tscn"
const FADE_TIME: float = 0.25
## Wartezeit zwischen dem Stoppen der Klänge und dem Quit (Audio-Tion löst Stimmen ab).
const QUIT_DELAY: float = 0.15

var _is_busy: bool = false
var _is_quitting: bool = false
var _layer: CanvasLayer
var _fade: ColorRect
var _music: LoopPlayer


## Overlay aufbauen und die FPS-Schicht ergänzen, sobald es sie gibt.
func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	# Der exportierte Server hat weder Bild noch Ton (und deren Dateien nicht).
	if OS.has_feature("dedicated_server"):
		return
	_apply_app_icon()
	_build_overlay()
	_add_fps_overlay()
	_add_music()


## Setzt das Spiel-Logo zur Laufzeit als App-Icon. Nötig, damit auch beim Start über die
## Godot-Binary (Editor/Terminal) das Dock unter macOS das Logo statt des Godot-Icons zeigt.
func _apply_app_icon() -> void:
	var path: String = ProjectSettings.get_setting("application/config/icon", "")
	var texture: Texture2D = load(path) as Texture2D if ResourceLoader.exists(path) else null
	if texture == null:
		push_warning("App-Icon nicht gefunden: %s" % path)
		return
	DisplayServer.set_icon(texture.get_image())


## Hintergrundmusik: läuft über alle Szenen weiter (nur Wiedergabe, keine Logik).
func _add_music() -> void:
	var music := LoopPlayer.new()
	music.name = "Music"
	add_child(music)
	music.start_loop(SoundPaths.MUSIC, &"Music", SoundPaths.MUSIC_DB)
	_music = music


## Beendet das Spiel sauber: erst alle Klang-Spieler stoppen, dann kurz warten
## (die Audio-Tion gibt ihre Stimmen erst beim nächsten Update frei), dann quit.
func quit_clean() -> void:
	if _is_quitting:
		return
	_is_quitting = true
	AudioShutdown.stop_all(get_tree().root)
	var timer: SceneTreeTimer = get_tree().create_timer(QUIT_DELAY)
	timer.timeout.connect(get_tree().quit)


## Close-Anfrage des Fensters (oder Cmd+Q): sauber beenden statt hart abbrechen.
func _notification(what: int) -> void:
	if what == Node.NOTIFICATION_WM_CLOSE_REQUEST:
		quit_clean()


## Eigene CanvasLayer-Schicht ganz oben mit einem schwarzen Farbrechteck.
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


## FPS-Overlay erst hinzufügen, wenn die Szene später existiert.
func _add_fps_overlay() -> void:
	if not ResourceLoader.exists(FPS_OVERLAY):
		return
	var scene: PackedScene = load(FPS_OVERLAY) as PackedScene
	if scene != null:
		_layer.add_child(scene.instantiate())


## True, solange der Wechsel läuft (währenddessen werden Klicks blockiert).
func is_busy() -> bool:
	return _is_busy


## Blendet ein, wechselt die Szene und blendet wieder aus.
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
		# Zuletzt im Baum: bekommt Eingaben vor der Welt.
		get_tree().root.move_child(screen, -1)
		WorldLoader.run(screen)
	await _tween_fade(0.0)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_is_busy = false


## Nur einblenden (etwa vor dem Beenden).
func fade_out() -> void:
	await _tween_fade(1.0)


## Alpha-Wert des Farbrechtecks weich tweenen.
func _tween_fade(target_alpha: float) -> void:
	var tween: Tween = create_tween()
	tween.tween_property(_fade, "modulate:a", target_alpha, FADE_TIME)
	await tween.finished
