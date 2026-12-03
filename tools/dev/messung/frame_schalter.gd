extends RefCounted
## Startschalter der Frame-Messung (nur zur Laufzeit, nichts wird gespeichert):
## "frei" ohne VSync und Kappe, "nurvsync" ohne Kappe, "nurkappe" ohne VSync,
## "mailbox" Mailbox-VSync ohne Kappe, "sparmodus" `OS.low_processor_usage_mode`,
## "vollbild" exklusives Vollbild (sonst Fenster immer obenauf).


## Nach vorn holen, Schalter setzen und den wirksamen Stand ausgeben.
static func apply() -> void:
	var args := OS.get_cmdline_user_args()
	# Immer obenauf: ein verdecktes Fenster drosselt macOS auf ein Bild je Sekunde.
	var full := "vollbild" in args
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_ALWAYS_ON_TOP, not full)
	if full:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN)
	DisplayServer.window_move_to_foreground()
	if "frei" in args:
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		Engine.max_fps = 0
	if "nurvsync" in args:
		Engine.max_fps = 0
	if "nurkappe" in args:
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	if "mailbox" in args:
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_MAILBOX)
		Engine.max_fps = 0
	if "sparmodus" in args:
		OS.low_processor_usage_mode = true
	print(
		(
			"FRAME vsync=%d max_fps=%d sparmodus=%s Modus=%d vorn=%s"
			% [
				DisplayServer.window_get_vsync_mode(),
				Engine.max_fps,
				OS.low_processor_usage_mode,
				DisplayServer.window_get_mode(),
				DisplayServer.window_is_focused()
			]
		)
	)
