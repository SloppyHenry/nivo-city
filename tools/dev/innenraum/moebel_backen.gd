extends SceneTree
## Writes the pieces that houses take from their furniture list (see [InteriorPiece]).
##   godot --path . --script tools/dev/start.gd -- res://tools/dev/innenraum/moebel_backen.gd \
##     [<name begins with>|alles]
## Needs a window. Run it again after changing a furniture model; unchanged ones are skipped.
## End: "MOEBEL-BACKEN …".


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	var piece_class: GDScript = load("res://src/world/interiors/pieces/interior_piece.gd")
	var maker: GDScript = load("res://tools/dev/innenraum/piece_maker.gd")
	var sources: GDScript = load("res://tools/dev/innenraum/piece_sources.gd")
	DirAccess.make_dir_recursive_absolute(str(piece_class.get("DIR")))
	var only := Array(OS.get_cmdline_user_args()).filter(
		func(a: String) -> bool: return not a.begins_with("res://")
	)
	var made := 0
	var brightest := 0.0
	var bytes := 0
	var everything := "alles" in only
	var all: Dictionary = sources.call(&"all")
	for part: String in all:
		var out := str(piece_class.call(&"path", part))
		var stamp := FileAccess.get_md5(str(all[part]))
		if not only.is_empty() and not everything and not part.begins_with(str(only[0])):
			continue
		if not everything and ResourceLoader.exists(out) and str(load(out).get("source")) == stamp:
			continue
		var root := (load(str(all[part])) as PackedScene).instantiate()
		var piece: Resource = maker.call(&"make", root)
		root.free()
		piece.set("source", stamp)
		for p: float in piece.get("light_power"):
			brightest = maxf(brightest, p)
		ResourceSaver.save(piece, out, ResourceSaver.FLAG_COMPRESS)
		bytes += FileAccess.get_file_as_bytes(out).size()
		made += 1
	print("MOEBEL-BACKEN %d von %d neu, %.1f MB" % [made, all.size(), bytes / 1048576.0])
	print("MOEBEL-BACKEN hellstes Licht %.1f" % brightest)
	quit()
