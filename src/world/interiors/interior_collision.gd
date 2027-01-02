class_name InteriorCollision
extends RefCounted
## Collision of one floor as a triangle mesh. Thread-safe.
## Doors: the shells often have frame and neon parts in the opening, and the
## floor inside is 0.25 m above the street (step at the facade). So per door
## all faces in the passage are dropped (horizontal ones only above
## [const FLAT_LOW], otherwise the floor would be missing), and a flat ramp leads from
## the street onto the inner floor; otherwise the figure gets stuck at the threshold.

## Triangles in one shape: more take longer to attach than a frame has time.
const PART := 12000
## Half width and half depth of the passage (m), heights cut free.
const PASS_HALF_WIDTH := 0.5
const PASS_HALF_DEPTH := 0.9
const PASS_LOW := 0.02
const PASS_HIGH := 2.2
const FLAT_LOW := 0.4
## Ramp: starts this far in front of the door on the street, is at the top at [const RAMP_TOP]
## (in front of the facade) and runs flat to behind the door.
const UPSTAIRS := 2.0
const RAMP_OUT := 1.9
const RAMP_TOP := 0.8
const RAMP_IN := 0.5
const RAMP_HALF_WIDTH := 0.6


## Triangles of all [meshes] as a face list, without door passages; plus ramps.
## [doors]: catalog doors ({pos, richtung}); [floor_top]: inner floor at the door.
static func faces(meshes: Array[ArrayMesh], doors: Array, floor_top: float) -> PackedVector3Array:
	var lists := []
	for mesh: ArrayMesh in meshes:
		lists.append(InteriorMesh.surfaces(mesh))
	return faces_of(lists, doors, floor_top)


## Like [method faces] on [method InteriorMesh.surfaces] lists (without RenderingServer).
static func faces_of(lists: Array, doors: Array, floor_top: float) -> PackedVector3Array:
	var out := PackedVector3Array()
	for surfs: Array in lists:
		for surf: Array in surfs:
			_add_surface(surf[0], doors, out)
	for d: Variant in doors:
		_add_ramp(d as Dictionary, floor_top, out)
	return out


## [param face_list] in shapes of at most [constant PART] triangles each ([InteriorSolid]).
static func shapes(face_list: PackedVector3Array) -> Array[Shape3D]:
	var out: Array[Shape3D] = []
	for from: int in range(0, maxi(face_list.size(), 1), PART * 3):
		out.append(shape(face_list.slice(from, from + PART * 3)))
	return out


static func shape(face_list: PackedVector3Array) -> ConcavePolygonShape3D:
	var cps := ConcavePolygonShape3D.new()
	cps.backface_collision = true
	cps.set_faces(face_list)
	return cps


## Is [p] in the cut-free passage of a door?
static func in_passage(p: Vector3, doors: Array) -> bool:
	for d: Variant in doors:
		var door := d as Dictionary
		var rel := p - (door["pos"] as Vector3)
		if rel.y < PASS_LOW or rel.y > PASS_HIGH:
			continue
		var dir: Vector3 = door["richtung"]
		var side := Vector3(-dir.z, 0.0, dir.x)
		# `tiefe`: columns or steps in front of the door, cut free that far out.
		var along := rel.dot(dir)
		var out := maxf(float(door.get("tiefe", 0.0)), PASS_HALF_DEPTH)
		if absf(rel.dot(side)) <= PASS_HALF_WIDTH and along >= -PASS_HALF_DEPTH and along <= out:
			return true
	return false


static func _add_surface(arrays: Array, doors: Array, out: PackedVector3Array) -> void:
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	if idx.is_empty():
		idx = PackedInt32Array(range(verts.size()))
	# Doors may stand on a rock or a plinth: heights count from there.
	var sill := (doors[0]["pos"] as Vector3).y if not doors.is_empty() else 0.0
	for t: int in range(0, idx.size() - 2, 3):
		var a := verts[idx[t]]
		var b := verts[idx[t + 1]]
		var c := verts[idx[t + 2]]
		var mid := (a + b + c) / 3.0
		var flat := absf((b - a).cross(c - a).normalized().y) > 0.95
		if (
			not doors.is_empty()
			and (not flat or mid.y - sill > FLAT_LOW)
			and in_passage(mid, doors)
		):
			continue
		# Wide ledges reach into the opening although their middle lies outside.
		if (
			flat
			and mid.y - sill > FLAT_LOW
			and _reaches_passage(AABB(a, Vector3.ZERO), b, c, doors)
		):
			continue
		# Floating parts (barrier arms) reaching into the opening.
		var low := minf(a.y, minf(b.y, c.y))
		var top := maxf(a.y, maxf(b.y, c.y))
		if not flat and low - sill > FLAT_LOW and top - sill <= PASS_HIGH:
			if _reaches_passage(AABB(a, Vector3.ZERO), b, c, doors):
				continue
		out.append(a)
		out.append(b)
		out.append(c)


static func _reaches_passage(box: AABB, b: Vector3, c: Vector3, doors: Array) -> bool:
	box = box.expand(b).expand(c)
	for d: Variant in doors:
		var door := d as Dictionary
		var pos: Vector3 = door["pos"]
		var near := pos.clamp(box.position, box.end)
		if in_passage(Vector3(near.x, box.position.y, near.z), doors):
			return true
	return false


static func _add_ramp(door: Dictionary, floor_top: float, out: PackedVector3Array) -> void:
	var pos: Vector3 = door["pos"]
	if absf(pos.y - floor_top) > UPSTAIRS:  # a door of another floor
		floor_top = pos.y
	var dir: Vector3 = door["richtung"]
	var side := Vector3(-dir.z, 0.0, dir.x) * RAMP_HALF_WIDTH
	var low := pos + dir * RAMP_OUT
	var top := Vector3(pos.x, floor_top + 0.01, pos.z) + dir * RAMP_TOP
	var inner := Vector3(pos.x, floor_top + 0.01, pos.z) - dir * RAMP_IN
	for q: Array in [[low, top], [top, inner]]:
		var p0: Vector3 = q[0]
		var p1: Vector3 = q[1]
		out.append_array([p0 - side, p0 + side, p1 + side, p0 - side, p1 + side, p1 - side])
