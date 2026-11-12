class_name DisplayApplier
extends RefCounted
## Wendet DisplaySettings in einer festen Reihenfolge auf den DisplayServer an:
## Bildschirm, Fenstermodus, Fenstergröße, VSync, Bildrate.
##
## Reine Hilfsklasse (statisch), ohne eigenen Zustand.


## Bildschirmwechsel: nur wenn die Anfrage gültig und der Index vorhanden ist.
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


## Fenstergröße und Mittelung nur im Fenster- bzw. rahmenlosen Modus.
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


## VSync-Modus aus der Auswahl.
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


## Aktuelle Bildwiederholrate des Bildschirms, notfalls 60 Hertz.
static func monitor_fps() -> int:
	var rate: float = DisplayServer.screen_get_refresh_rate()
	if rate <= 0.0:
		return 60
	return roundi(rate)


## Anzahl der Bildschirme.
static func screen_count() -> int:
	return DisplayServer.get_screen_count()


## Zielbildschirm der Einstellungen: die gespeicherte Wahl, sonst der aktuelle.
static func target_screen(settings: DisplaySettings) -> int:
	if settings.screen >= 0 and settings.screen < screen_count():
		return settings.screen
	return DisplayServer.window_get_current_screen()


## Größe eines Bildschirms.
static func screen_size(index: int) -> Vector2i:
	return DisplayServer.screen_get_size(index)


## Deutsche Bezeichnung eines Bildschirms mit Größe und Bildwiederholrate.
static func screen_label(index: int) -> String:
	var size: Vector2i = screen_size(index)
	var hz: int = roundi(DisplayServer.screen_get_refresh_rate(index))
	return "Bildschirm %d (%d×%d, %d Hz)" % [index + 1, size.x, size.y, hz]


## Setzt alle Display-Einstellungen; im Headless-Modus ausschließlich die Rate.
static func apply(settings: DisplaySettings) -> void:
	if DisplayServer.get_name() == "headless":
		_apply_max_fps(settings)
		return
	_apply_screen(settings)
	_apply_window_mode(settings)
	_apply_size(settings)
	_apply_vsync(settings)
	_apply_max_fps(settings)
