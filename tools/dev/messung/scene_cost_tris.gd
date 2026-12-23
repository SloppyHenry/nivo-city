extends RefCounted
## Who draws the triangles: all drawables in the camera's view for `scene_cost.gd` ("tris"),
## summed by the branch they hang under and by their name without numbers.

const LINES := 45

static var _digits := RegEx.create_from_string("[-@,_]*[0-9]+")


## Prints the heaviest groups seen by the camera of [param world].
static func dump(world: Node3D) -> void:
	var cam := world.get_viewport().get_camera_3d()
	var planes := cam.get_frustum()
	var sums := {}
	for n: Node in world.find_children("*", "GeometryInstance3D", true, false):
		var gi := n as GeometryInstance3D
		if not gi.is_visible_in_tree():
			continue
		var box := gi.global_transform * gi.get_aabb()
		var dist := cam.global_position.distance_to(box.get_center())
		var end := gi.visibility_range_end
		if end > 0.0 and dist > end or dist < gi.visibility_range_begin:
			continue
		var tris := _tris(gi)
		if tris == 0:
			continue
		var s: Array = sums.get_or_add(_key(world, gi), [0, 0, 0, 0, 0])
		if _seen(planes, box):
			s[0] += tris
			s[1] += _surfaces(gi)
			s[2] += 1
		if gi.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF and dist < 200.0:
			s[3] += tris
			s[4] += 1
	var keys := sums.keys()
	keys.sort_custom(func(a: String, b: String) -> bool: return sums[a][0] > sums[b][0])
	for k: String in keys.slice(0, LINES):
		var s: Array = sums[k]
		print(
			(
				"COST tris %-60s tris=%d surfaces=%d nodes=%d shadow_tris=%d shadow_nodes=%d"
				% [k, s[0], s[1], s[2], s[3], s[4]]
			)
		)


## Prints what casts shadows in the reach of the lamps with shadows, heaviest first. A lamp draws
## its shadow anew in every frame in which one of these moves.
static func dump_lamps(world: Node3D) -> void:
	var sums := {}
	var lamps := 0
	for l: Node in world.find_children("*", "OmniLight3D", true, false):
		var lamp := l as OmniLight3D
		if not lamp.shadow_enabled or not lamp.is_visible_in_tree():
			continue
		lamps += 1
		var reach := AABB(lamp.global_position, Vector3.ZERO).grow(lamp.omni_range)
		for n: Node in world.find_children("*", "GeometryInstance3D", true, false):
			var gi := n as GeometryInstance3D
			var off := gi.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			if off or not gi.is_visible_in_tree():
				continue
			if (gi.global_transform * gi.get_aabb()).intersects(reach):
				var s: Array = sums.get_or_add(_key(world, gi), [0, 0, 0])
				s[0] += _tris(gi)
				s[1] += _surfaces(gi)
				s[2] += 1
	var keys := sums.keys()
	keys.sort_custom(func(a: String, b: String) -> bool: return sums[a][0] > sums[b][0])
	print("COST lamps with shadows=%d" % lamps)
	for k: String in keys.slice(0, LINES):
		print("COST lamp %-60s tris=%d surfaces=%d nodes=%d" % ([k] + sums[k]))


static func _key(world: Node3D, n: Node) -> String:
	var path := String(world.get_path_to(n)).split("/")
	return _digits.sub("%s/%s" % ["/".join(path.slice(0, 2)), n.name], "", true)


static func _seen(planes: Array[Plane], box: AABB) -> bool:
	for p: Plane in planes:
		if p.is_point_over(box.get_support(-p.normal)):
			return false
	return true


static func _mesh(gi: GeometryInstance3D) -> Mesh:
	if gi is MeshInstance3D:
		return (gi as MeshInstance3D).mesh
	if gi is MultiMeshInstance3D and (gi as MultiMeshInstance3D).multimesh != null:
		return (gi as MultiMeshInstance3D).multimesh.mesh
	return null


static func _surfaces(gi: GeometryInstance3D) -> int:
	var mesh := _mesh(gi)
	return mesh.get_surface_count() if mesh != null else 0


static func _tris(gi: GeometryInstance3D) -> int:
	var mesh := _mesh(gi)
	if mesh == null:
		return 0
	var n := 0
	for s: int in mesh.get_surface_count():
		n += _count(mesh, s)
	if gi is MultiMeshInstance3D:
		var mm := (gi as MultiMeshInstance3D).multimesh
		n *= mm.visible_instance_count if mm.visible_instance_count >= 0 else mm.instance_count
	return n


static func _count(mesh: Mesh, s: int) -> int:
	if mesh is ArrayMesh:
		var am := mesh as ArrayMesh
		var i := am.surface_get_array_index_len(s)
		return (i if i > 0 else am.surface_get_array_len(s)) / 3
	return mesh.get_faces().size() / 3
