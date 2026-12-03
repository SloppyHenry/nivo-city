extends SceneTree
## Innenräume im echten Spiel (GI Phase B): startet die Welt im Spielmodus,
## läuft mit der Spielfigur in ein betretbares Gebäude, fährt Aufzug, misst
## Bildzeiten und macht Bilder.
##   godot --always-on-top --path . --resolution 1280x720 --script tools/dev/innenraum/innen_spiel.gd \
##     -- [--ohne-bilder]
## Bilder: user://innen_spiel/*.png. Ende: Messtabelle, "INNEN SPIEL ERGEBNIS".

const SHOTS := "user://innen_spiel/"

var _args := OS.get_cmdline_user_args()


func _initialize() -> void:
	SaveGame.root = "user://spielstaende_e2e"
	MapLibrary.root = "user://karten_e2e"
	AvatarStore.path = "user://avatar_e2e.json"
	GameContext.play_only = true
	GameContext.net_mode = GameContext.Net.NONE
	DirAccess.make_dir_recursive_absolute(SHOTS)
	change_scene_to_file("res://src/world/world.tscn")
	_run.call_deferred()


func _run() -> void:
	AudioServer.set_bus_mute(AudioServer.get_bus_index(&"Master"), true)
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_ALWAYS_ON_TOP, true)
	var lauf: Node = (load("res://tools/dev/innenraum/innen_spiel_lauf.gd") as GDScript).new()
	root.add_child(lauf)
	await lauf.call(&"start", not _args.has("--ohne-bilder"))
	quit()
