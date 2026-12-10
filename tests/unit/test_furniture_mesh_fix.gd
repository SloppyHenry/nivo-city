extends "res://tests/test_case.gd"
## Repairs of the street furniture GLBs ([FurnitureMeshFix]).


## Stop sign: the pole stays behind the plate front; the rebuilt plate (B106) has
## no gap, so the fix adds no gap quad.
func test_sign_pole_behind_plate() -> void:
	var root: Node3D = load("res://assets/models/strasse/schild_stop.glb").instantiate()
	var mi := root.find_child("schild_stop", true, false) as MeshInstance3D
	var raw := mi.mesh as ArrayMesh
	var fixed := FurnitureMeshFix.fixed(raw, true)
	var plate_front := INF
	var pole_front := INF
	for s: int in fixed.get_surface_count():
		var verts: PackedVector3Array = fixed.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]
		var name := fixed.surface_get_name(s)
		for v: Vector3 in verts:
			if name == "vx_3a3846":
				pole_front = minf(pole_front, v.z)
			elif name == "vx_f4f0ff":
				plate_front = minf(plate_front, v.z)
	assert_true(pole_front > plate_front, "Mast vor der Tafel: %.3f" % pole_front)
	var before: int = raw.surface_get_arrays(0)[Mesh.ARRAY_VERTEX].size()
	var after: int = fixed.surface_get_arrays(0)[Mesh.ARRAY_VERTEX].size()
	assert_eq(after, before, "Geschlossene Tafel wurde verändert.")
	root.free()


## Trash can: the neon band stands proud of the body instead of in its walls.
func test_trash_can_band_off_wall() -> void:
	var root: Node3D = load("res://assets/models/strasse/muelleimer.glb").instantiate()
	var mi := root.find_child("muelleimer", true, false) as MeshInstance3D
	var fixed := FurnitureMeshFix.fixed(mi.mesh as ArrayMesh, false)
	var body := AABB()
	var band := AABB()
	for s: int in fixed.get_surface_count():
		var box := FurnitureMeshFix._box(fixed.surface_get_arrays(s)[Mesh.ARRAY_VERTEX])
		if fixed.surface_get_name(s).contains("neon"):
			band = box
		elif box.size.x > body.size.x:
			body = box
	assert_true(band.size.x > body.size.x, "Band liegt in der Wand: %s / %s" % [band, body])
	root.free()
