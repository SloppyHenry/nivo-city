@warning_ignore_start("untyped_declaration", "unsafe_method_access")
@warning_ignore_start("unsafe_property_access", "unsafe_call_argument")
extends SceneTree
## Triangles and surfaces of the near and far stage of all building models of a map, heaviest
## first (count in the map x triangles).
## Call: godot --headless --path . --script tools/dev/start.gd -- \
##   res://tools/dev/messung/far_cost.gd <map folder>


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	MapSource.active_dir = OS.get_cmdline_user_args()[1]
	var city := CityBuildings.new()
	root.add_child(city)
	var count := {}
	for p: GlbPlacement in city.placements:
		var key := "%s/%s" % [p.group, p.model]
		if not BuildingBatch.is_plant(key):
			count[key] = int(count.get(key, 0)) + 1
	var rows := []
	for key: String in count:
		var far := _tris(BuildingAssets.far_mesh(key))
		var near := _tris(BuildingAssets.near_mesh(key))
		rows.append([far[0] * count[key], key, count[key], far, near, BuildingAssets.fern_ab(key)])
	rows.sort_custom(func(a, b): return a[0] > b[0])
	var sum := 0
	for r in rows:
		sum += r[0]
	print(
		(
			"FAR models %d, houses %d, far triangles %.2f M"
			% [rows.size(), city.placements.size(), sum / 1e6]
		)
	)
	for r in rows.slice(0, 25):
		print("FAR %8d %-44s x%-4d far %s near %s from %d m" % r)
	quit()


## [triangles, vertices, surfaces, LOD levels] of [param mesh].
static func _tris(mesh: Mesh) -> Array:
	var out := [0, 0, mesh.get_surface_count(), 0]
	for s: int in mesh.get_surface_count():
		var data := RenderingServer.mesh_get_surface(mesh.get_rid(), s)
		var n := int(data.get("index_count", 0))
		out[0] += (n if n > 0 else int(data["vertex_count"])) / 3
		out[1] += int(data["vertex_count"])
		out[3] += (data.get("lods", []) as Array).size()
	return out
