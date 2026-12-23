extends SceneTree
## Indoor movement in the real game, with real input: slanted into the elevator of a tower,
## up and down the stairs of an old town house, through an apartment and the chip shop.
##   godot --path . --resolution 1280x720 --script tools/dev/start.gd -- \
##     res://tools/dev/innenraum/bewegung_spiel.gd [lift,treppe,wohnung,bude]
## Images: user://bewegung_spiel/*.png. End: "BEWEGUNG SPIEL ERGEBNIS".

const SHOTS := "user://bewegung_spiel/"


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	var setup: GDScript = load("res://tools/dev/innenraum/innen_start.gd")
	setup.call(&"isolate", SHOTS)
	change_scene_to_file("res://src/world/world.tscn")
	AudioServer.set_bus_mute(AudioServer.get_bus_index(&"Master"), true)
	var parts := PackedStringArray(["lift", "treppe", "wohnung", "bude"])
	var args := OS.get_cmdline_user_args()
	if args.size() > 0 and not args[-1].begins_with("res://"):
		parts = args[-1].split(",")
	var lauf: Node = (load("res://tools/dev/innenraum/bewegung_spiel_lauf.gd") as GDScript).new()
	root.add_child(lauf)
	var ok: bool = await lauf.call(&"start", parts)
	quit(0 if ok else 1)
