extends Node
## Autoload "SceneRouter": wechselt Szenen mit einer schwarzen Blende und legt
## die FPS-Schicht einmalig über alles.
##
## Läuft unabhängig vom Zeitmaß (PROCESS_MODE_ALWAYS).

const MAIN_MENU: String = "res://src/ui/main_menu/main_menu.tscn"
const WORLD: String = "res://src/world/world.tscn"
const FPS_OVERLAY: String = "res://src/ui/components/fps_overlay.tscn"
const FADE_TIME: float = 0.25

var _is_busy: bool = false
var _layer: CanvasLayer
var _fade: ColorRect


## Overlay aufbauen und die FPS-Schicht ergänzen, sobald es sie gibt.
func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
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
	var err: Error = get_tree().change_scene_to_file(scene_path)
	if err != OK:
		push_error("Szenenwechsel nach %s fehlgeschlagen: %s" % [scene_path, error_string(err)])
	await get_tree().process_frame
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
