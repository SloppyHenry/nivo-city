extends SceneTree
## Street heights in a window: load time, grade limits on Neontal and after generating
## mountains, junction plateaus, building a raised street with Page Up, save and reload.
##   godot --path . --script tools/dev/abnahme/p1_strassenhoehen.gd [-- alt]
## "alt": old way without the Rust profile (comparison, only load and limits).
## Output "P1 ok|FEHLER <Name>", measurements "P1 MESSUNG …", last line "P1 ERGEBNIS n/m".
## Untyped and without class references: the run (`p1_run.gd`) is only loaded once the
## world stands, so no class gets compiled before the autoloads.

const CACHE_DIR := "user://cache"
const CACHE_KIND := "gelaendestrassen"


func _initialize() -> void:
	for f: String in DirAccess.get_files_at(CACHE_DIR):
		if f.begins_with(CACHE_KIND):
			DirAccess.remove_absolute(CACHE_DIR.path_join(f))
	var t0 := Time.get_ticks_usec()
	change_scene_to_file("res://src/build/build_world.tscn")
	_go(t0)


func _go(t0: int) -> void:
	while current_scene == null or current_scene.get_node_or_null("BuildMode") == null:
		await process_frame
	AudioServer.set_bus_mute(AudioServer.get_bus_index(&"Master"), true)
	var runner: RefCounted = load("res://tools/dev/abnahme/p1_run.gd").new()
	var code: int = await runner.call("run", self, t0, OS.get_cmdline_user_args().has("alt"))
	quit(code)
