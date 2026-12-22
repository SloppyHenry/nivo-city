class_name DisplayApplier
extends RefCounted
## Applies DisplaySettings to the DisplayServer in a fixed order:
## screen, window mode, window size, VSync, frame rate.
##
## Pure helper class (static), without its own state.

## Base size of the UI; in a smaller window the edges (and menu entries) would be cut off.
const MIN_WINDOW := Vector2i(640, 360)

## Window mode, screen and size applied last. The colour sliders come through here on every
## step and must not move or resize the window each time.
static var _window: Array = []


## Screen change: only if the request is valid and the index exists.
static func _apply_screen(settings: DisplaySettings) -> void:
	if settings.screen < 0:
		return
	if settings.screen < DisplayServer.get_screen_count():
		DisplayServer.window_set_current_screen(settings.screen)
	else:
		push_warning("Bildschirm %d nicht vorhanden" % settings.screen)


## Fenstermodus inklusive Rahmenlos-Flag.
static func _apply_window_mode(settings: DisplaySettings) -> void:
	match settings.window_mode:
		SettingsOptions.WindowMode.WINDOWED:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
			DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, false)
		SettingsOptions.WindowMode.BORDERLESS:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
			DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, true)
		SettingsOptions.WindowMode.FULLSCREEN:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
		SettingsOptions.WindowMode.EXCLUSIVE:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN)


## Window size and centering only in windowed or borderless mode.
static func _apply_size(settings: DisplaySettings) -> void:
	match settings.window_mode:
		SettingsOptions.WindowMode.WINDOWED, SettingsOptions.WindowMode.BORDERLESS:
			DisplayServer.window_set_size(settings.resolution)
			var screen: int = DisplayServer.window_get_current_screen()
			var origin: Vector2i = DisplayServer.screen_get_position(screen)
			var area: Vector2i = DisplayServer.screen_get_size(screen)
			DisplayServer.window_set_position(origin + (area - settings.resolution) / 2)
		_:
			pass


## VSync mode from the selection.
static func _apply_vsync(settings: DisplaySettings) -> void:
	match settings.vsync:
		SettingsOptions.VSync.DISABLED:
			DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		SettingsOptions.VSync.ENABLED:
			DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED)
		SettingsOptions.VSync.ADAPTIVE:
			DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ADAPTIVE)
		SettingsOptions.VSync.MAILBOX:
			DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_MAILBOX)


## Bildrate: -1 bedeutet Monitorrate, 0 bedeutet unbegrenzt.
static func _apply_max_fps(settings: DisplaySettings) -> void:
	if settings.max_fps == -1:
		Engine.max_fps = monitor_fps()
	else:
		Engine.max_fps = settings.max_fps


## Current refresh rate of the screen, 60 Hz as a fallback.
static func monitor_fps() -> int:
	var rate: float = DisplayServer.screen_get_refresh_rate()
	if rate <= 0.0:
		return 60
	return roundi(rate)


## Number of screens.
static func screen_count() -> int:
	return DisplayServer.get_screen_count()


## Target screen of the settings: the saved choice, otherwise the current one.
static func target_screen(settings: DisplaySettings) -> int:
	if settings.screen >= 0 and settings.screen < screen_count():
		return settings.screen
	return DisplayServer.window_get_current_screen()


## Size of a screen.
static func screen_size(index: int) -> Vector2i:
	return DisplayServer.screen_get_size(index)


## German label of a screen with size and refresh rate.
static func screen_label(index: int) -> String:
	var size: Vector2i = screen_size(index)
	var hz: int = roundi(DisplayServer.screen_get_refresh_rate(index))
	return "Bildschirm %d (%d×%d, %d Hz)" % [index + 1, size.x, size.y, hz]


## Applies all display settings; in headless mode only the rate.
static func apply(settings: DisplaySettings) -> void:
	if DisplayServer.get_name() == "headless":
		_apply_max_fps(settings)
		return
	DisplayServer.window_set_min_size(MIN_WINDOW)
	var window: Array = [settings.screen, settings.window_mode, settings.resolution]
	if window != _window:
		_window = window
		_apply_screen(settings)
		_apply_window_mode(settings)
		_apply_size(settings)
	_apply_vsync(settings)
	_apply_max_fps(settings)
