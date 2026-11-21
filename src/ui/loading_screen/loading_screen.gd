class_name LoadingScreen
extends Control
## Ladescreen beim Spielstart.
##
## Fordert das Hauptmenü im Hintergrund an, zeigt den Fortschritt an und wechselt
## nach der Mindestanzeigedauer zum geladenen Menü.

const MIN_SHOW_TIME: float = 0.6
const PERCENT_FACTOR: int = 100
const BAR_BORDER_WIDTH: int = 1
const PULSE_MIN_ALPHA: float = 0.72
const PULSE_MAX_ALPHA: float = 1.0
const PULSE_DURATION: float = 0.9

enum LoadState { LOADING, READY, FAILED, SWITCHING }

@onready var _background: ColorRect = %Background
@onready var _title: Label = %Title
@onready var _bar: ProgressBar = %ProgressBar
@onready var _status: Label = %StatusLabel

var _state: LoadState = LoadState.LOADING
var _elapsed: float = 0.0
var _error_message: String = ""
var _progress_values: Array[float] = [0.0]


## Baut das Theme auf, färbt die UI aus der Palette und startet den Ladevorgang.
func _ready() -> void:
	theme = NeonThemeBuilder.build()
	_apply_colors()
	_start_title_pulse()
	_set_progress(0.0)
	var error: Error = ResourceLoader.load_threaded_request(SceneRouter.MAIN_MENU)
	if error != OK:
		_fail("Ladeanfrage fehlgeschlagen: %s" % error_string(error))


## Zählt die Anzeigezeit, fragt den Ladestatus ab und wechselt bei Bedarf.
func _process(delta: float) -> void:
	if _state == LoadState.SWITCHING:
		return
	_elapsed += delta
	if _state == LoadState.LOADING:
		_poll_loading()
	if _elapsed < MIN_SHOW_TIME:
		return
	match _state:
		LoadState.READY:
			_switch_to_loaded_scene()
		LoadState.FAILED:
			_switch_to_fallback()
		_:
			pass


## Liefert den auf 0..100 begrenzten Prozentwert für einen Fortschritt 0..1.
static func progress_percent(fraction: float) -> int:
	return clampi(roundi(fraction * float(PERCENT_FACTOR)), 0, PERCENT_FACTOR)


## Formatiert den Fortschritt als Statuszeile.
static func format_progress(fraction: float) -> String:
	return "LADE ... " + str(progress_percent(fraction)) + " %"


## Setzt alle Farben ausschließlich aus NeonPalette.
func _apply_colors() -> void:
	_background.color = NeonPalette.NIGHT_SKY
	_title.add_theme_color_override("font_color", NeonPalette.NEON_PINK)
	_title.add_theme_color_override("font_outline_color", NeonPalette.NEON_CYAN)
	_title.add_theme_constant_override("outline_size", 2)
	_status.add_theme_color_override("font_color", NeonPalette.UI_TEXT_DIM)
	var fill: StyleBoxFlat = StyleBoxFlat.new()
	fill.bg_color = NeonPalette.UI_ACCENT
	fill.set_corner_radius_all(0)
	var track: StyleBoxFlat = StyleBoxFlat.new()
	track.bg_color = NeonPalette.FOG
	track.border_color = NeonPalette.AMBIENT
	track.set_border_width_all(BAR_BORDER_WIDTH)
	track.set_corner_radius_all(0)
	_bar.add_theme_stylebox_override("fill", fill)
	_bar.add_theme_stylebox_override("background", track)


## Startet die sanfte Helligkeitsbewegung des Titels.
func _start_title_pulse() -> void:
	var tween: Tween = create_tween()
	tween.set_loops()
	tween.tween_property(_title, "modulate:a", PULSE_MIN_ALPHA, PULSE_DURATION)
	tween.tween_property(_title, "modulate:a", PULSE_MAX_ALPHA, PULSE_DURATION)


## Fragt den Thread-Status ab und übernimmt Fortschritt oder Fehler.
func _poll_loading() -> void:
	var status: ResourceLoader.ThreadLoadStatus = ResourceLoader.load_threaded_get_status(
		SceneRouter.MAIN_MENU, _progress_values
	)
	var fraction: float = _progress_values[0] if not _progress_values.is_empty() else 0.0
	_set_progress(fraction)
	match status:
		ResourceLoader.THREAD_LOAD_LOADED:
			_state = LoadState.READY
			_set_progress(1.0)
		ResourceLoader.THREAD_LOAD_FAILED, ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
			_fail(
				"Threadladen von %s fehlgeschlagen (Status %d)." % [SceneRouter.MAIN_MENU, status]
			)
		_:
			pass


## Aktualisiert Balken und Statustext.
func _set_progress(fraction: float) -> void:
	var clamped: float = clampf(fraction, 0.0, 1.0)
	var percent: int = progress_percent(clamped)
	_bar.value = float(percent)
	_status.text = format_progress(clamped)


## Meldet einen Fehler und merkt den Fallback für die Mindestzeit vor.
func _fail(reason: String) -> void:
	if _state == LoadState.FAILED or _state == LoadState.SWITCHING:
		return
	_error_message = reason
	_state = LoadState.FAILED
	push_error("LoadingScreen: " + reason)


## Wechselt zum geladenen Hauptmenü oder fällt bei Fehlern zurück.
func _switch_to_loaded_scene() -> void:
	var packed: PackedScene = ResourceLoader.load_threaded_get(SceneRouter.MAIN_MENU) as PackedScene
	if packed == null:
		_fail("Geladenes Hauptmenü ist keine PackedScene.")
		_switch_to_fallback()
		return
	_state = LoadState.SWITCHING
	var error: Error = get_tree().change_scene_to_packed(packed)
	if error != OK:
		push_error("LoadingScreen: Szenenwechsel fehlgeschlagen: %s" % error_string(error))
		_switch_to_fallback()


## Wechselt per Dateipfad zum Hauptmenü.
func _switch_to_fallback() -> void:
	_state = LoadState.SWITCHING
	if not _error_message.is_empty():
		push_error("LoadingScreen: Fallback nach Fehler: " + _error_message)
	var error: Error = get_tree().change_scene_to_file(SceneRouter.MAIN_MENU)
	if error != OK:
		push_error("LoadingScreen: Fallback-Szenenwechsel fehlgeschlagen: %s" % error_string(error))
