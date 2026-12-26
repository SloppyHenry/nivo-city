class_name SnowCaps
extends RefCounted
## Snow caps on buildings: from a model mesh one slab per upward face (roofs,
## ledges, cornices, sills; no foliage). The slabs sit on
## the faces and get their thickness in snow_cap.gdshader from the snow cover,
## so from the street a white band shows along every roof edge – in voxel
## steps like the buildings. Only edges at the border of a flat area get side
## walls. Along those edges the cap leans out over the edge (UV2 = outward
## direction per vertex). Each border wall has two parts: the wall up to the
## shoulder and a 45° chamfer from the shoulder to the flat top (UV.x 0 foot,
## [constant SHOULDER] shoulder, 1 top), so the edge reads as a soft-voxel
## bevel while the top stays flat. Cached per mesh (and mode).
## Mode VEHICLE: only the plain surface
## of a car body and no glass (UV.y = 1), for snow on roof, bonnet and boot.

## Faces whose normal points up at least this much carry snow.
const MIN_UP := 0.9
## Crown boxes of trees stand askew: their tops carry snow too.
const MIN_UP_PLANT := 0.62
## Faces smaller than this (m²) are skipped (details, noise).
const MIN_AREA := 0.01
## Ledges narrower than this (m) with the building above them stay bare: dozens of thin
## white lines made the facades look striped.
const MIN_LEDGE := 0.35
## Faces at least this wide (m) carry the full cap; narrower ones (sills,
## ledges, curbs) get a proportionally thinner, smooth cap.
const FULL_WIDTH := 2.0
## Grid for matching shared edges (m).
const SNAP := 0.01
## Height share of the wall below the chamfer (the chamfer is the rest).
const SHOULDER := 0.78
## Modes of [method request].
const BUILDING := 0
const VEHICLE := 1
const PLANT := 2
const BANK := 3
const PROP := 4

static var _cache: Dictionary = {}
## Main-thread time spent on caps since start (µs), for the load report.
static var build_usec := 0
static var _waiting: Dictionary = {}
## Running worker tasks by the ids of [member _waiting].
static var _tasks: Dictionary = {}


## True while worker threads are still building snow cap meshes.
static func is_busy() -> bool:
	return not _waiting.is_empty()


## Calls [param done] with the cap mesh of [param mesh] (null if it has no
## snowy faces; callers check). The caps are built on a worker thread, so loading does not
## wait for them; they appear a moment later. Cached per mesh.
## [param mode]: [constant BUILDING], [constant VEHICLE] or [constant PLANT].
static func request(mesh: Mesh, done: Callable, mode := BUILDING) -> void:
	if mesh == null:
		return
	var id := mesh.get_instance_id() * 4 + mode
	if _cache.has(id):
		done.call(_cache[id])
		return
	if _waiting.has(id):
		(_waiting[id] as Array).append(done)
		return
	_waiting[id] = [done]
	var t0 := Time.get_ticks_usec()
	var surfaces: Array = []
	for s: int in mesh.get_surface_count():
		surfaces.append(mesh.surface_get_arrays(s))
	build_usec += Time.get_ticks_usec() - t0
	_tasks[id] = WorkerThreadPool.add_task(
		func() -> void:
			var arrays := build_arrays(surfaces, mode)
			(func() -> void: _finish(id, arrays, mode)).call_deferred()
	)


static func _finish(id: int, arrays: Array, mode: int) -> void:
	# The pool keeps a task with everything it holds (here the copied mesh data, over 1 GB for a
	# city) until someone waits for it.
	if _tasks.has(id):
		WorkerThreadPool.wait_for_task_completion(int(_tasks[id]))
		_tasks.erase(id)
	var caps: ArrayMesh = null
	if not arrays.is_empty():
		caps = _to_mesh(arrays, SnowCapMaterials.for_mode(mode))
	_cache[id] = caps
	var calls: Array = _waiting.get(id, [])
	_waiting.erase(id)
	for c: Callable in calls:
		if c.is_valid():
			c.call(caps)


## Synchronous variant (small meshes).
static func build(mesh: Mesh, mat: Material = null) -> ArrayMesh:
	var surfaces: Array = []
	for s: int in mesh.get_surface_count():
		surfaces.append(mesh.surface_get_arrays(s))
	var arrays := build_arrays(surfaces)
	if arrays.is_empty():
		return null
	return _to_mesh(arrays, mat if mat != null else SnowCapMaterials.building())


static func _to_mesh(arrays: Array, mat: Material) -> ArrayMesh:
	var out_mesh := ArrayMesh.new()
	out_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	out_mesh.surface_set_material(0, mat)
	return out_mesh


## Mesh arrays of the caps for the surface arrays [param surfaces]; empty if
## nothing carries snow. Pure (runs on worker threads).
static func build_arrays(surfaces: Array, mode := BUILDING) -> Array:
	var vehicle := mode == VEHICLE
	var tris := PackedVector3Array()
	for k: int in surfaces.size():
		# Cars: the first surface is the plain body, the second the glow parts.
		if vehicle and k > 0:
			break
		_collect(surfaces[k], tris, mode)
	if mode == BUILDING:
		tris = _open_only(tris, SnowCapRoof.new(surfaces))
	elif mode == PLANT:
		tris = SnowCapPatches.solid(tris, MIN_AREA)
	if tris.is_empty():
		return []
	# Point ids (snapped) and edge keys as integers: string keys cost seconds.
	var ids := {}
	var pid := PackedInt32Array()
	pid.resize(tris.size())
	for i: int in tris.size():
		var pk := _point_key(tris[i])
		var id: int = ids.get(pk, -1)
		if id < 0:
			id = ids.size()
			ids[pk] = id
		pid[i] = id
	# Scale per point: width of the narrowest face it belongs to (a long thin
	# sill is narrow, a roof wide), relative to FULL_WIDTH.
	var scale := PackedFloat32Array()
	scale.resize(ids.size())
	scale.fill(1.0)
	for i: int in range(0, tris.size(), 3):
		var a := tris[i]
		var b := tris[i + 1]
		var c := tris[i + 2]
		var s := clampf(_width(a, b, c) / FULL_WIDTH, 0.08, 1.0)
		for j: int in 3:
			scale[pid[i + j]] = minf(scale[pid[i + j]], s)
	var count := {}
	var tri_of := {}
	for i: int in range(0, tris.size(), 3):
		for j: int in 3:
			var k := _edge_id(pid[i + j], pid[i + (j + 1) % 3])
			count[k] = int(count.get(k, 0)) + 1
			tri_of[k] = i * 3 + j
	# Outward direction per point: sum over its border edges, pointing away
	# from the triangle centre (winding does not matter).
	var push := PackedVector3Array()
	push.resize(ids.size())
	var border: Array = []
	for k: int in count:
		if count[k] != 1:
			continue
		var code: int = tri_of[k]
		var i: int = code / 9 * 3
		var j: int = code % 3
		var p := tris[i + j]
		var q := tris[i + (j + 1) % 3]
		var m := (tris[i] + tris[i + 1] + tris[i + 2]) / 3.0
		var out := (q - p).cross(Vector3.UP).normalized()
		if out.dot((p + q) * 0.5 - m) < 0.0:
			out = -out
		border.append([p, q, out, pid[i + j], pid[i + (j + 1) % 3]])
		push[pid[i + j]] += out
		push[pid[i + (j + 1) % 3]] += out
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var uv2s := PackedVector2Array()
	for i: int in tris.size():
		verts.append(tris[i])
		normals.append(Vector3.UP)
		uvs.append(Vector2(1.0, scale[pid[i]]))
		uv2s.append(_push(push[pid[i]]))
	for b: Array in border:
		var p: Vector3 = b[0]
		var q: Vector3 = b[1]
		var out: Vector3 = b[2]
		var pp := _push(push[b[3]])
		var pq := _push(push[b[4]])
		var sp := scale[b[3]]
		var sq := scale[b[4]]
		# Wall from the foot (UV.x 0) to the shoulder, then the chamfer to the top.
		for band: Vector2 in [Vector2(0.0, SHOULDER), Vector2(SHOULDER, 1.0)]:
			verts.append_array([p, q, q, p, q, p])
			uvs.append_array(
				[
					Vector2(band.x, sp),
					Vector2(band.x, sq),
					Vector2(band.y, sq),
					Vector2(band.x, sp),
					Vector2(band.y, sq),
					Vector2(band.y, sp)
				]
			)
			uv2s.append_array([pp, pq, pq, pp, pq, pp])
			for n: int in 6:
				normals.append(out)
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_TEX_UV2] = uv2s
	return arrays


## Upward, non-foliage, non-glowing triangles of one surface into [param tris]
## (wound so that they face up).
static func _collect(arrays: Array, tris: PackedVector3Array, mode := BUILDING) -> void:
	var v: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var col: Variant = arrays[Mesh.ARRAY_COLOR]
	var uv: Variant = arrays[Mesh.ARRAY_TEX_UV] if mode == VEHICLE else null
	var idx: Variant = arrays[Mesh.ARRAY_INDEX]
	var n: int = (idx as PackedInt32Array).size() if idx != null else v.size()
	for t: int in range(0, n - 2, 3):
		var i0 := t
		var i1 := t + 1
		var i2 := t + 2
		if idx != null:
			i0 = idx[t]
			i1 = idx[t + 1]
			i2 = idx[t + 2]
		var a := v[i0]
		var b := v[i1]
		var c := v[i2]
		var cr := (b - a).cross(c - a)
		var area := cr.length() * 0.5
		if area < (0.00001 if mode == PLANT else MIN_AREA):
			continue
		var nrm := cr / (area * 2.0)
		# Up faces wind clockwise, so theirs is negative; plants carry none underneath.
		if (-nrm.y if mode == PLANT else absf(nrm.y)) < (MIN_UP_PLANT if mode == PLANT else MIN_UP):
			continue
		if mode != PLANT and col != null and _skip_color((col as PackedColorArray)[i0]):
			continue
		# Car glass (UV.y = 1) stays clear.
		if uv != null and (uv as PackedVector2Array)[i0].y > 0.5:
			continue
		if nrm.y < 0.0:
			# Godot winds front faces clockwise: keep the order whose normal
			# (b - a) x (c - a) points down, as the source mesh does for up faces.
			tris.append_array([a, b, c])
		else:
			tris.append_array([a, c, b])


## The faces of [param tris] that are not under [param roof] (no snow in lobbies), without
## thin ledges on the facade.
static func _open_only(tris: PackedVector3Array, roof: SnowCapRoof) -> PackedVector3Array:
	var out := PackedVector3Array()
	for i: int in range(0, tris.size(), 3):
		var a := tris[i]
		var b := tris[i + 1]
		var c := tris[i + 2]
		if not roof.covers(a, b, c) and not (_width(a, b, c) < MIN_LEDGE and roof.beside(a, b, c)):
			out.append_array([a, b, c])
	return out


## Narrowest extent of a triangle (m).
static func _width(a: Vector3, b: Vector3, c: Vector3) -> float:
	var longest := maxf(a.distance_to(b), maxf(b.distance_to(c), c.distance_to(a)))
	return (b - a).cross(c - a).length() / maxf(longest, 0.001)


## Foliage (green dominant) stays free; neon strips on roof edges get covered
## like everything else, so the cap reaches over the edge there too.
static func _skip_color(c: Color) -> bool:
	return c.g - maxf(c.r, c.b) > 0.08


## Outward push of a corner (xz, at most length 1.4 at outer corners).
static func _push(d: Vector3) -> Vector2:
	return Vector2(d.x, d.z).limit_length(1.4)


static func _point_key(v: Vector3) -> Vector3i:
	return Vector3i((v / SNAP).round())


static func _edge_id(a: int, b: int) -> int:
	return mini(a, b) * 0x100000000 + maxi(a, b)
