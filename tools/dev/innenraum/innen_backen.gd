extends SceneTree
## Writes the baked mesh data of all enterable models (see [InteriorBake]).
##   godot --path . --script tools/dev/innenraum/innen_backen.gd [-- <group>/…]
## Needs a window (reads the meshes from the graphics memory). Run it again after changing
## a house model.


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	var bake_class: GDScript = load("res://src/world/interiors/interior_bake.gd")
	var catalog: Object = (load("res://src/world/interiors/interior_catalog.gd") as GDScript).call(
		&"load_file"
	)
	DirAccess.make_dir_recursive_absolute(str(bake_class.get("DIR")))
	var assets: GDScript = load("res://src/world/assets/building_assets.gd")
	var path_of := func(k: String) -> String: return assets.call(&"path", k)
	var only := OS.get_cmdline_user_args()
	var done := 0
	var bytes := 0
	for key: String in catalog.keys():
		if not only.is_empty() and not key.begins_with(only[0]):
			continue
		if (
			bool(catalog.entry(key).get("erzeugt", false))
			or not ResourceLoader.exists(str(path_of.call(key)))
		):
			continue
		var scene := load(str(path_of.call(key))) as PackedScene
		var root := scene.instantiate()
		var bake: Resource = bake_class.new()
		var wanted: Array = bake_class.call(&"needed", root)
		for pair: Array in wanted:
			var mesh: ArrayMesh = pair[1]
			var list := []
			for s: int in mesh.get_surface_count():
				list.append(mesh.surface_get_arrays(s))
			(bake.get("surfaces") as Dictionary)[int(pair[0])] = list
		root.free()
		var out := str(bake_class.call(&"path", key))
		ResourceSaver.save(bake, out, ResourceSaver.FLAG_COMPRESS)
		bytes += FileAccess.get_file_as_bytes(out).size()
		done += 1
	print("BACKEN %d Modelle, %.1f MB" % [done, bytes / 1048576.0])
	quit()
