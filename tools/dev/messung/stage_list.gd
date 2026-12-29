@warning_ignore_start("untyped_declaration", "unsafe_method_access", "unsafe_call_argument")
extends SceneTree
## Triangles per stage of the far (or near) meshes of building and plant models, heaviest first:
##   godot --headless --path . --script tools/dev/start.gd -- \
##     res://tools/dev/messung/stage_list.gd far|near <group>...


func _initialize() -> void:
	var rows := []
	var args := OS.get_cmdline_user_args()
	for group: String in args.slice(2):
		for f: String in DirAccess.get_files_at("res://assets/models/" + group):
			if not f.ends_with(".glb.import"):
				continue
			var key := group + "/" + f.get_basename().get_basename()
			var near := args[1] == "near"
			var mesh := BuildingAssets.near_mesh(key) if near else BuildingAssets.far_mesh(key)
			if mesh != null:
				rows.append(_row(key, mesh))
	rows.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	for r: Array in rows.slice(0, 70):
		print("STAGE ", r)
	quit()


func _row(key: String, mesh: Mesh) -> Array:
	var whole := 0
	var out := []
	for s: int in mesh.get_surface_count():
		var data := RenderingServer.mesh_get_surface(mesh.get_rid(), s)
		var wide: int = 2 if data["vertex_count"] <= 65536 else 4
		var stages := [int(data.get("index_count", data["vertex_count"])) / 3]
		for l: Dictionary in data.get("lods", []):
			stages.append("%d@%.2f" % [l["index_data"].size() / wide / 3, l["edge_length"]])
		whole += stages[0]
		out.append([str(mesh.surface_get_material(s)).get_slice("#", 0).left(24), stages])
	return [whole, key, BuildingAssets.fern_ab(key), out]
