class_name HomeAreas
extends RefCounted
## Surfaces of single rooms and walls ([code]flaechen[/code] of the home state) and textured
## ceilings: thin sheets in front of the room as built, cut to their area in Rust
## (`einrichtung_zuschnitt.rs`). Without such areas nothing is added.

const SHEET := &"flaeche"
## Triangles of the room by kind, kept as long as its floor stands.
const SOUP := &"flaechen_netz"
const KINDS: Array[String] = ["wand", "boden", "decke"]
## Gap between an own wall and its paper (m).
const LIFT := 0.004


## Shows the areas of [param state] in [param room]; [param frame]: node at the room centre.
static func dress(room: InteriorRoom, state: Dictionary, frame: Node3D) -> void:
	_clear(room)
	_own_walls(room, state)
	if room.model == null or not _needed(state):
		return
	for kind: String in KINDS:
		var soup := _soup(room, frame.position if frame != room.floor_node() else Vector3.ZERO)
		var part := soup[kind] as Array
		var sheets := HomeRules.surface_sheets(state, kind, part[0], part[1])
		for id: String in sheets:
			var parent := room.ceiling_node() if kind == "decke" else room.floor_node()
			if parent == null:
				parent = room.floor_node()
			parent.add_child(_sheet(sheets[id] as Array, id, kind, soup["shift"]))


static func _needed(state: Dictionary) -> bool:
	return (
		not (state.get("flaechen", {}) as Dictionary).is_empty()
		or str(state.get("decke", HomeSurfaceLook.PLAIN_CEILING)) != HomeSurfaceLook.PLAIN_CEILING
	)


static func _clear(room: InteriorRoom) -> void:
	for n: Node in room.find_children("Flaeche*", "MeshInstance3D", true, false):
		if n.has_meta(SHEET):
			n.get_parent().remove_child(n)
			n.queue_free()


static func _sheet(part: Array, id: String, kind: String, shift: Vector3) -> MeshInstance3D:
	var corners: PackedVector3Array = part[0]
	for i: int in corners.size():
		corners[i] += shift
	var mi := _node(corners, part[1])
	mi.set_surface_override_material(0, HomeFurnishing.surface_material(id, kind))
	return mi


static func _node(corners: PackedVector3Array, normals: PackedVector3Array) -> MeshInstance3D:
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = corners
	arrays[Mesh.ARRAY_NORMAL] = normals
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var mi := MeshInstance3D.new()
	mi.name = "Flaeche"
	mi.mesh = mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.set_meta(SHEET, true)
	return mi


## {wand, boden, decke: [corners, normals], shift}: triangles in room coordinates with the
## floor at y = 0; [code]shift[/code] leads back into the mesh.
static func _soup(room: InteriorRoom, centre: Vector3) -> Dictionary:
	var floor_node := room.floor_node()
	if floor_node.has_meta(SOUP):
		return floor_node.get_meta(SOUP)
	var shift := centre + Vector3(0.0, HomeEditorSnap.FLOOR_Y, 0.0)
	var out := {"shift": shift}
	for kind: String in KINDS:
		out[kind] = [PackedVector3Array(), PackedVector3Array()]
	var roles := room.model.room_meta.get("lichtrollen", {}) as Dictionary
	for child: Node in floor_node.get_children():
		var mi := child as MeshInstance3D
		if mi == null or mi.mesh == null or mi.has_meta(SHEET):
			continue
		for s: int in mi.mesh.get_surface_count():
			var mat := mi.mesh.surface_get_material(s)
			var role := str(roles.get(mat.resource_name, "")) if mat != null else ""
			if role == "wand" or role == "boden":
				_add(out[role], mi.mesh, s, shift)
			if role == "boden":  # its underside is the ceiling of the storey below
				_add(out["decke"], mi.mesh, s, shift)
	var ceiling := room.ceiling_node()
	for child: Node in ceiling.get_children() if ceiling != null else []:
		var mi := child as MeshInstance3D
		for s: int in mi.mesh.get_surface_count() if mi != null and mi.mesh != null else 0:
			_add(out["decke"], mi.mesh, s, shift)
	floor_node.set_meta(SOUP, out)
	return out


static func _add(part: Array, mesh: Mesh, surface: int, shift: Vector3) -> void:
	var arrays := mesh.surface_get_arrays(surface)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var raw: Variant = arrays[Mesh.ARRAY_INDEX]
	var index: PackedInt32Array = raw if raw != null else PackedInt32Array(range(verts.size()))
	var corners := part[0] as PackedVector3Array
	var dirs := part[1] as PackedVector3Array
	for i: int in index:
		corners.append(verts[i] - shift)
		dirs.append(normals[i])
	part[0] = corners
	part[1] = dirs


## Own walls: the wallpaper of the home on the wall, other papers in front of its sides.
static func _own_walls(room: InteriorRoom, state: Dictionary) -> void:
	var holder := HomeFurnishing.holder_of(room)
	if holder == null:
		return
	var along_x := {}
	for w: Dictionary in state.get("waende", []):
		var dx := absf(float(w["x1"]) - float(w["x0"]))
		along_x[str(w["uid"])] = dx >= absf(float(w["z1"]) - float(w["z0"]))
	var areas := state.get("flaechen", {}) as Dictionary
	var plain := str(state.get("wand", ""))
	for child: Node in holder.get_children():
		var mi := child as MeshInstance3D
		if mi == null or not mi.has_meta("wall_uid"):
			continue
		var uid := str(mi.get_meta("wall_uid"))
		mi.material_override = HomeFurnishing.own_wall_material(plain, mi.position)
		for side: String in ["a", "b"]:
			var id := str(areas.get("wand:%s:%s" % [uid, side], ""))
			if not id.is_empty():
				var out := Vector3.BACK if along_x.get(uid, true) else Vector3.RIGHT
				_paper(mi, out * (1.0 if side == "b" else -1.0), id)


static func _paper(wall: MeshInstance3D, out: Vector3, id: String) -> void:
	var half := (wall.mesh as BoxMesh).size * 0.5
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	InteriorBoxes.add(-half, half, verts, normals)
	var corners := PackedVector3Array()
	var dirs := PackedVector3Array()
	for i: int in verts.size():
		if normals[i].dot(out) > 0.9:
			corners.append(verts[i] + out * LIFT)
			dirs.append(out)
	var mi := _node(corners, dirs)
	mi.material_override = HomeFurnishing.own_wall_material(id, wall.position)
	wall.add_child(mi)
