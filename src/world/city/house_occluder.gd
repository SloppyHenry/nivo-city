class_name HouseOccluder
extends OccluderInstance3D
## Hides from the renderer what stands behind the houses of one stack ([BuildingBatch]): the
## solid cores of the model ([method BuildingAssets.cores]) as occluder. While someone can look
## into a house ([method open]) or it is hidden, its cores are left out.

const SUFFIX := "_verdecker"
## Most boxes per model.
const MOST := 4
## Smaller models (m) get no cores, they hide next to nothing.
const LEAST := 5.0
## Rust side of the boxes; missing without the native library.
const NATIVE := &"HouseCoreNative"
## Triangles of a box by [method AABB.get_endpoint]; the bottom stands on the ground.
const SIDES: Array[int] = [
	0, 1, 3, 0, 3, 2, 4, 5, 7, 4, 7, 6, 0, 1, 5, 0, 5, 4, 2, 3, 7, 2, 7, 6, 1, 3, 7, 1, 7, 5
]

## Areas (world) without occluders: owner id -> AABB.
static var _open := {}
## All occluders there are.
static var _all: Array[HouseOccluder] = []

var _cores := PackedVector3Array()
var _houses: Array[Transform3D] = []
## Bounds of the cores per house (world), and which houses are left out right now.
var _boxes: Array[AABB] = []
var _out: Array[int] = []


## Occluder of the houses [param xfs] of model [param key], null if the model has no cores.
static func of(label: String, key: String, xfs: Array[Transform3D]) -> HouseOccluder:
	var cores := BuildingAssets.cores(key)
	if cores.is_empty():
		return null
	var bounds := AABB(cores[0], Vector3.ZERO)
	for c: Vector3 in cores:
		bounds = bounds.expand(c)
	var node := HouseOccluder.new()
	node.name = label + SUFFIX
	node._cores = cores
	node._houses = xfs
	for xf: Transform3D in xfs:
		node._boxes.append(xf * bounds)
	_all.append(node)
	node._build()
	return node


## Cores for the mesh cache: boxes inside the near stage, closed by the corners [param doors]
## ([method door_corners]), and inside the far stage.
static func bake(near: Mesh, doors: PackedVector3Array, far: Mesh) -> PackedVector3Array:
	var size := near.get_aabb().size
	if minf(size.x, minf(size.y, size.z)) < LEAST or not ClassDB.class_exists(NATIVE):
		return PackedVector3Array()
	var closed := _corners(near, Transform3D.IDENTITY)
	closed.append_array(doors)
	var shells: Array[PackedVector3Array] = [closed, _corners(far, Transform3D.IDENTITY)]
	return ClassDB.class_call_static(NATIVE, &"boxes", shells, MOST)


## Triangle corners of the door leaves below [param root]: parts named with one of
## [param leaves] that do not belong to a part named with one of [param skip].
static func door_corners(
	root: Node3D, leaves: PackedStringArray, skip: PackedStringArray
) -> PackedVector3Array:
	var out := PackedVector3Array()
	if not ClassDB.class_exists(NATIVE):
		return out
	for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		if GlbFlattener._skipped(mi, root, leaves) and not GlbFlattener._skipped(mi, root, skip):
			out.append_array(_corners(mi.mesh, GlbFlattener._relative(mi, root)))
	return out


static func _corners(mesh: Mesh, by: Transform3D) -> PackedVector3Array:
	var out := PackedVector3Array()
	for s: int in mesh.get_surface_count():
		var a := mesh.surface_get_arrays(s)
		var index: PackedInt32Array = (
			a[Mesh.ARRAY_INDEX] if a[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
		)
		var part: PackedVector3Array = ClassDB.class_call_static(
			NATIVE, &"corners", a[Mesh.ARRAY_VERTEX], index, by
		)
		out.append_array(part)
	return out


## No occluder reaches into [param area] (world) until [method close] or until the node
## [param who] leaves the tree.
static func open(who: Object, area: AABB) -> void:
	var id := who.get_instance_id()
	var leave := close.bind(who)
	if who is Node and not (who as Node).tree_exiting.is_connected(leave):
		(who as Node).tree_exiting.connect(leave)
	_open[id] = area
	_refresh(area)


static func close(who: Object) -> void:
	var id := who.get_instance_id()
	if _open.has(id):
		var area: AABB = _open[id]
		_open.erase(id)
		_refresh(area)


## Everything below [param root] is drawn even behind an occluder: it may stand inside a house
## and be seen through an open door.
static func never_hide(root: Node) -> void:
	for part: Node in root.find_children("*", "GeometryInstance3D", true, false):
		(part as GeometryInstance3D).ignore_occlusion_culling = true


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		_all.erase(self)


## The open areas changed within [param area].
static func _refresh(area: AABB) -> void:
	for node: HouseOccluder in _all:
		for box: AABB in node._boxes:
			if box.intersects(area):
				if node._left_out() != node._out:
					node._build()
				break


func _left_out() -> Array[int]:
	var out: Array[int] = []
	for i: int in _boxes.size():
		for id: int in _open:
			# Whoever is freed without ever having been in the tree could not close.
			if is_instance_id_valid(id) and _boxes[i].intersects(_open[id] as AABB):
				out.append(i)
				break
	return out


func _build() -> void:
	_out = _left_out()
	var corners := PackedVector3Array()
	var index := PackedInt32Array()
	for i: int in _houses.size():
		if _out.has(i):
			continue
		for c: int in range(0, _cores.size(), 2):
			var box := AABB(_cores[c], _cores[c + 1] - _cores[c])
			var at := corners.size()
			for e: int in 8:
				corners.append(_houses[i] * box.get_endpoint(e))
			for k: int in SIDES:
				index.append(at + k)
	if index.is_empty():
		occluder = null
		return
	var shape := ArrayOccluder3D.new()
	shape.set_arrays(corners, index)
	occluder = shape
