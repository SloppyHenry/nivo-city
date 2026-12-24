extends RefCounted
## Test runs use their own saves, maps and avatar, and play alone.


static func isolate(shots: String) -> void:
	SaveGame.root = "user://spielstaende_e2e"
	MapLibrary.root = "user://karten_e2e"
	AvatarStore.path = "user://avatar_e2e.json"
	GameContext.play_only = true
	GameContext.net_mode = GameContext.Net.NONE
	DirAccess.make_dir_recursive_absolute(shots)


## The settings switch vsync back on; a covered window would then draw one frame per second.
static func free_run() -> void:
	if DisplayServer.window_get_vsync_mode() != DisplayServer.VSYNC_DISABLED:
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		Engine.max_fps = 60
