extends SceneTree
## Smoothness of the curb lines and sidewalk widths over a whole map ([StreetSmoothCheck])
## plus the seam measures ([StreetSeamCheck]); optional pictures from above.
##   godot --headless --path . --script tools/dev/start.gd -- \
##     res://tools/dev/karten/street_smooth.gd [tag:<name>] [crop:<x>:<z>:<half width m>] …
## Pictures: `.tmp/shots/smooth_<tag>_<n>.png`.

const SIZE := 900

var _img: Image
var _origin := Vector2.ZERO
var _scale := 1.0


func _initialize() -> void:
	var map: MapData = MapStore.load_map(MapSource.NEONTAL_DIR)
	var plan := MapPlan.to_plan(map, GroundHeight.new())
	var graph := StreetGraph.build(plan)
	var t := Time.get_ticks_msec()
	var meshes := StreetMesher.build(graph, plan)
	print("SMOOTH flaechen_ms=%d dreiecke=%s" % [Time.get_ticks_msec() - t, meshes.tri_counts])
	var res := StreetSmoothCheck.run(graph, meshes)
	print("SMOOTH %s" % StreetSmoothCheck.text(res))
	for key: String in res:
		for s: Vector3 in res[key]["spots"]:
			print("SMOOTH STELLE %s %.2f bei (%.1f, %.1f)" % [key, s.y, s.x, s.z])
	var paved: Array = [StreetPlazas.build(graph, plan).paved]
	var seams := StreetSeamCheck.run(graph, meshes, paved)
	print("SMOOTH NAHT %s" % StreetSeamCheck.line(seams))
	for key: String in ["luecke", "stufe", "ueberlappung", "splitter", "gehweg_loch"]:
		for s: Vector3 in seams.get(key, [0, 0, 0, []])[3]:
			print("SMOOTH NAHTSTELLE %s %.3f bei (%.1f, %.1f)" % [key, s.y, s.x, s.z])
	var marks := StreetMarkings.build(graph, plan)
	_pictures(meshes, marks, paved[0])
	quit(0)


func _pictures(
	meshes: StreetMesher.MeshSet, marks: StreetMarkings.MarkingSet, paved: StreetMesher.Surface
) -> void:
	var tag := "neu"
	var count := 0
	DirAccess.make_dir_recursive_absolute(".tmp/shots")
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("tag:"):
			tag = arg.trim_prefix("tag:")
		if not arg.begins_with("crop:"):
			continue
		var q := arg.split(":")
		var half := float(q[3])
		_origin = Vector2(float(q[1]) - half, float(q[2]) - half)
		_scale = SIZE / (half * 2.0)
		_img = Image.create(SIZE, SIZE, false, Image.FORMAT_RGBA8)
		_img.fill(NeonPalette.NIGHT_SKY)
		_surface(paved, NeonPalette.NEON_VIOLET.darkened(0.7))
		_surface(meshes.sidewalk, NeonPalette.NEON_VIOLET.darkened(0.3))
		_surface(meshes.asphalt, NeonPalette.ASPHALT.lightened(0.4))
		_surface(meshes.curb, NeonPalette.NEON_CYAN)
		_surface(marks.median, NeonPalette.NEON_GREEN.darkened(0.6))
		_surface(marks.white, NeonPalette.MARKING_WHITE)
		_surface(marks.yellow, NeonPalette.MARKING_YELLOW)
		_img.save_png(".tmp/shots/smooth_%s_%d.png" % [tag, count])
		count += 1


func _surface(surf: StreetMesher.Surface, color: Color) -> void:
	for t: int in range(0, surf.indices.size(), 3):
		var tri: Array[Vector2] = []
		for k: int in 3:
			var v := surf.verts[surf.indices[t + k]]
			tri.append((Vector2(v.x, v.z) - _origin) * _scale)
		var lo := tri[0].min(tri[1]).min(tri[2]).max(Vector2.ZERO)
		var hi := tri[0].max(tri[1]).max(tri[2]).min(Vector2(SIZE - 1, SIZE - 1))
		for y: int in range(int(lo.y), int(hi.y) + 1):
			for x: int in range(int(lo.x), int(hi.x) + 1):
				var p := Vector2(x + 0.5, y + 0.5)
				if Geometry2D.point_is_inside_triangle(p, tri[0], tri[1], tri[2]):
					_img.set_pixel(x, y, color)
