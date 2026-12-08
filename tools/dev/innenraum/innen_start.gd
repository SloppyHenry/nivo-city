extends RefCounted
## Test runs use their own saves, maps and avatar, and play alone.


static func isolate(shots: String) -> void:
	SaveGame.root = "user://spielstaende_e2e"
	MapLibrary.root = "user://karten_e2e"
	AvatarStore.path = "user://avatar_e2e.json"
	GameContext.play_only = true
	GameContext.net_mode = GameContext.Net.NONE
	DirAccess.make_dir_recursive_absolute(shots)
