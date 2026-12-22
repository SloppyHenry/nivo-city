@tool
class_name LoadingScreen
extends Control
## Loading screen at game start.
##
## Requests the main menu in the background, then builds it (with its city) behind
## this screen and only steps aside once frames run smoothly. Before, the bar
## ended at "file loaded" and the menu froze for seconds while its city was built.

const MIN_SHOW_TIME: float = 0.6
const PERCENT_FACTOR: int = 100
const BAR_BORDER_WIDTH: int = 1
const PULSE_MIN_ALPHA: float = 0.72
const PULSE_MAX_ALPHA: float = 1.0
const PULSE_DURATION: float = 0.9
## Share of the bar for reading the files; the rest is building and warming up.
const FILE_SHARE: float = 0.5
const BUILD_SHARE: float = 0.6
## Frame time (ms) below which a frame counts as calm, and how many in a row release.
const CALM_MS: float = 36.0
const CALM_FRAMES: int = 30
const MIN_SETTLE_MS: int = 1200
const SETTLE_LIMIT_MS: int = 12000
## Exponential smoothing speed for the progress bar fill.
const BAR_FOLLOW: float = 8.0

enum LoadState { LOADING, READY, FAILED, SWITCHING }

@onready var _background: ColorRect = %Background
@onready var _title: TextureRect = %Title
@onready var _bar: ProgressBar = %ProgressBar
@onready var _status: Label = %StatusLabel

var _state: LoadState = LoadState.LOADING
var _elapsed: float = 0.0
var _error_message: String = ""
var _progress_values: Array[float] = [0.0]
var _target: float = 0.0
var _shown: float = 0.0


## Builds the theme, colors the UI from the palette and starts loading.
func _ready() -> void:
	theme = UiTheme.build()
	_apply_colors()
	if Engine.is_editor_hint():
		_show_progress(0.45)
		set_process(false)
		return
	_start_title_pulse()
	_show_progress(0.0)
	var error: Error = ResourceLoader.load_threaded_request(SceneRouter.MAIN_MENU)
	if error != OK:
		_fail("Ladeanfrage fehlgeschlagen: %s" % error_string(error))


## Counts the display time, polls the loading status and switches if needed.
func _process(delta: float) -> void:
	if Engine.is_editor_hint():
		return
	_smooth_bar(delta)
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


## Returns the percentage, clamped to 0..100, for a progress of 0..1.
static func progress_percent(fraction: float) -> int:
	return clampi(roundi(fraction * float(PERCENT_FACTOR)), 0, PERCENT_FACTOR)


## Formats the progress as a status line.
static func format_progress(fraction: float) -> String:
	return "LADE ... " + str(progress_percent(fraction)) + " %"


## Sets all colors exclusively from NeonPalette.
func _apply_colors() -> void:
	_background.color = NeonPalette.NIGHT_SKY
	_status.add_theme_font_override("font", UiFonts.sans())
	_status.add_theme_color_override("font_color", NeonMenuStyle.heading_color)
	NeonMenuStyle.style_progress_bar(_bar, 6.0)


## Starts the soft flicker of the neon logo.
func _start_title_pulse() -> void:
	var tween: Tween = create_tween()
	tween.set_loops()
	tween.tween_property(_title, "modulate:a", PULSE_MIN_ALPHA, PULSE_DURATION)
	tween.tween_property(_title, "modulate:a", PULSE_MAX_ALPHA, PULSE_DURATION)


## Polls the thread status and takes over progress or errors.
func _poll_loading() -> void:
	var status: ResourceLoader.ThreadLoadStatus = ResourceLoader.load_threaded_get_status(
		SceneRouter.MAIN_MENU, _progress_values
	)
	var fraction: float = _progress_values[0] if not _progress_values.is_empty() else 0.0
	_set_progress(fraction * FILE_SHARE)
	match status:
		ResourceLoader.THREAD_LOAD_LOADED:
			_state = LoadState.READY
			_set_progress(FILE_SHARE)
		ResourceLoader.THREAD_LOAD_FAILED, ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
			_fail(
				"Threadladen von %s fehlgeschlagen (Status %d)." % [SceneRouter.MAIN_MENU, status]
			)
		_:
			pass


## Advances the target progress (never goes backward).
func _set_progress(fraction: float) -> void:
	_target = maxf(_target, clampf(fraction, 0.0, 1.0))


## Smoothly eases the visible bar toward [_target].
func _smooth_bar(delta: float) -> void:
	if _shown < _target:
		var alpha := 1.0 - exp(-delta * BAR_FOLLOW)
		var next := _shown + (_target - _shown) * alpha + delta * 0.02
		_show_progress(minf(_target, next))


## Updates the bar and status text directly to [param fraction].
func _show_progress(fraction: float) -> void:
	_shown = clampf(fraction, 0.0, 1.0)
	_bar.value = _shown * float(PERCENT_FACTOR)
	_status.text = format_progress(_shown)


## Reports an error and schedules the fallback for the minimum time.
func _fail(reason: String) -> void:
	if _state == LoadState.FAILED or _state == LoadState.SWITCHING:
		return
	_error_message = reason
	_state = LoadState.FAILED
	push_error("LoadingScreen: " + reason)


## Switches to the loaded main menu or falls back on errors.
func _switch_to_loaded_scene() -> void:
	var packed: PackedScene = ResourceLoader.load_threaded_get(SceneRouter.MAIN_MENU) as PackedScene
	if packed == null:
		_fail("Geladenes Hauptmenü ist keine PackedScene.")
		_switch_to_fallback()
		return
	_state = LoadState.SWITCHING
	_build_behind(packed)


## Builds the menu behind this screen, waits for calm frames, then hands over.
func _build_behind(packed: PackedScene) -> void:
	_set_progress(FILE_SHARE)
	await get_tree().process_frame
	var menu: Node = packed.instantiate()
	var root := get_tree().root
	root.add_child(menu)
	root.move_child(self, -1)  # stays drawn on top
	_set_progress(BUILD_SHARE)
	var t0 := Time.get_ticks_msec()
	var last := Time.get_ticks_usec()
	var calm := 0
	while Time.get_ticks_msec() - t0 < SETTLE_LIMIT_MS:
		await get_tree().process_frame
		var now := Time.get_ticks_usec()
		var ms := float(now - last) / 1000.0
		last = now
		var elapsed := Time.get_ticks_msec() - t0
		if SnowCaps.is_busy():
			calm = 0
			continue
		calm = calm + 1 if ms < CALM_MS else 0
		var by_calm := minf(float(calm) / CALM_FRAMES, float(elapsed) / MIN_SETTLE_MS)
		var by_time := float(elapsed) / SETTLE_LIMIT_MS
		_set_progress(lerpf(BUILD_SHARE, 1.0, maxf(by_calm, by_time)))
		if calm >= CALM_FRAMES and elapsed >= MIN_SETTLE_MS:
			break
	_set_progress(1.0)
	var finish_t := create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	finish_t.tween_method(_show_progress, _shown, 1.0, 0.16)
	await finish_t.finished
	get_tree().current_scene = menu
	queue_free()


## Switches to the main menu by file path.
func _switch_to_fallback() -> void:
	_state = LoadState.SWITCHING
	if not _error_message.is_empty():
		push_error("LoadingScreen: Fallback nach Fehler: " + _error_message)
	var error: Error = get_tree().change_scene_to_file(SceneRouter.MAIN_MENU)
	if error != OK:
		push_error("LoadingScreen: Fallback-Szenenwechsel fehlgeschlagen: %s" % error_string(error))
