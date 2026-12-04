class_name NeonButton
extends Button
## Menüeintrag im Leitsystem-Stil (Leiste links statt Präfix) mit Glow-Puls;
## Maus-Hover holt den Fokus.

const GLOW_FACTOR: float = 1.6
const PULSE_TIME: float = 0.12

var _base_text: String = ""
var _tween: Tween
var _hover_sound: AudioStreamPlayer
var _click_sound: AudioStreamPlayer


## Grundtext übernehmen und die Signale für Fokus und Maus-Hover verbinden.
func _ready() -> void:
	_base_text = text
	theme_type_variation = UiTheme.MENU_ENTRY
	alignment = HORIZONTAL_ALIGNMENT_LEFT
	focus_mode = Control.FOCUS_ALL
	focus_entered.connect(_on_focus_entered)
	focus_exited.connect(_on_focus_exited)
	mouse_entered.connect(_on_mouse_entered)
	pressed.connect(_on_pressed_sound)
	_hover_sound = _make_player(SoundPaths.UI_HOVER)
	_click_sound = _make_player(SoundPaths.UI_CLICK)


## Beschriftung setzen.
func set_label(value: String) -> void:
	_base_text = value
	text = value


## Hover ohne Fokus holt den Fokus, deaktivierte Knöpfe bleiben ohne Fokus.
func _on_mouse_entered() -> void:
	if not disabled and not has_focus():
		grab_focus()


## Fokus: kurz aufleuchten.
func _on_focus_entered() -> void:
	# Godot zeigt den Fokus-Stil nur nach Tastatureingabe; das Menü soll die Auswahl
	# aber immer zeigen, deshalb ersetzt der Fokus-Stil hier die Grundfläche.
	add_theme_stylebox_override("normal", get_theme_stylebox("focus"))
	add_theme_color_override("font_color", get_theme_color("font_focus_color"))
	if _hover_sound != null:
		_hover_sound.play()
	_pulse()


## Fokus raus: den Glow zurücknehmen.
func _on_focus_exited() -> void:
	remove_theme_stylebox_override("normal")
	remove_theme_color_override("font_color")
	if _tween != null and _tween.is_valid():
		_tween.kill()
	modulate = Color.WHITE


## Alten Puls verwerfen und von einem hellen Modulate-Wert auf Weiß blenden.
func _pulse() -> void:
	if _tween != null and _tween.is_valid():
		_tween.kill()
	_tween = create_tween()
	modulate = NeonPalette.hdr(Color.WHITE, GLOW_FACTOR)
	_tween.tween_property(self, "modulate", Color.WHITE, PULSE_TIME * 2.0)


## Kurzer Klang-Player auf dem SFX-Bus.
func _make_player(path: String) -> AudioStreamPlayer:
	var player := AudioStreamPlayer.new()
	player.stream = load(path) as AudioStream
	player.bus = &"SFX"
	add_child(player)
	return player


## Klickklang beim Drücken.
func _on_pressed_sound() -> void:
	_click_sound.play()
